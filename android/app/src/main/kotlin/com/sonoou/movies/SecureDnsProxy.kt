package com.sonoou.movies

import android.content.Context
import okhttp3.Cache
import okhttp3.ConnectionPool
import okhttp3.Dispatcher
import okhttp3.Dns
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.dnsoverhttps.DnsOverHttps
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.nio.charset.StandardCharsets
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadFactory
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/**
 * Loopback-only HTTP/HTTPS forwarding proxy that resolves destination hostnames
 * using OkHttp's DnsOverHttps resolver. Never decrypts TLS and never logs
 * visited URLs or hostnames.
 */
class SecureDnsProxy(private val context: Context) {

    private class BlockedAddressException : IOException("Destination address blocked")

    private class BadRequestException : IOException("Malformed proxy request")

    @Volatile
    private var running = false

    @Volatile
    private var serverSocket: ServerSocket? = null

    @Volatile
    private var acceptThread: Thread? = null

    @Volatile
    private var dohResolver: DnsOverHttps? = null

    @Volatile
    private var strictMode: Boolean = false

    private var bootstrapClient: OkHttpClient? = null
    private var dohCache: Cache? = null
    private var workerExecutor: ThreadPoolExecutor? = null
    private var relayExecutor: ThreadPoolExecutor? = null

    private val activeSockets = ConcurrentHashMap.newKeySet<Socket>()
    private val lifecycleLock = Any()

    companion object {
        private const val LOOPBACK_HOST = "127.0.0.1"
        private const val ACCEPT_BACKLOG = 64
        private const val MAX_WORKERS = 64
        private const val MAX_RELAYS = 64
        private const val CONNECT_TIMEOUT_MS = 5_000
        private const val HEADER_READ_TIMEOUT_MS = 15_000
        private const val IDLE_TIMEOUT_MS = 60_000
        private const val BUFFER_SIZE = 8_192
        private const val MAX_LINE_BYTES = 8_192
        private const val MAX_HEADER_BYTES = 32_768
        private const val MAX_HEADERS = 100
        private const val DOH_CACHE_DIR = "doh_dns_cache"
        private const val DOH_CACHE_SIZE_BYTES = 2L * 1024L * 1024L

        private val BOOTSTRAP_HOSTS: Map<String, List<String>> = mapOf(
            "cloudflare-dns.com" to listOf(
                "1.1.1.1",
                "1.0.0.1",
                "2606:4700:4700::1111",
                "2606:4700:4700::1001"
            ),
            "dns.google" to listOf(
                "8.8.8.8",
                "8.8.4.4",
                "2001:4860:4860::8888",
                "2001:4860:4860::8844"
            ),
            "dns.adguard-dns.com" to listOf(
                "94.140.14.14",
                "94.140.15.15",
                "2a10:50c0::ad1:ff",
                "2a10:50c0::ad2:ff"
            )
        )

        fun isValidDohUrl(rawUrl: String): Boolean {
            val trimmed = rawUrl.trim()
            if (trimmed.isEmpty() || trimmed.any { it.isWhitespace() }) return false
            val parsed = trimmed.toHttpUrlOrNull() ?: return false
            return parsed.isHttps && parsed.host.isNotBlank()
        }
    }

    /**
     * Starts the local loopback proxy if not already running and configures the DoH provider.
     * Returns the bound localhost port, or -1 if starting/configuring fails.
     */
    fun startOrReconfigure(providerUrl: String, strict: Boolean): Int {
        val cleanUrl = providerUrl.trim()
        val parsedUrl = cleanUrl.toHttpUrlOrNull() ?: return -1
        if (!parsedUrl.isHttps || parsedUrl.host.isBlank()) return -1

        synchronized(lifecycleLock) {
            return try {
                val client = ensureBootstrapClient()
                val newDoh = buildDohResolver(client, cleanUrl)

                val existingSocket = serverSocket
                val alreadyListening = running && existingSocket != null && !existingSocket.isClosed

                if (alreadyListening) {
                    clearCacheAndConnections()
                    dohResolver = newDoh
                    strictMode = strict
                    existingSocket.localPort
                } else {
                    ensureExecutors()
                    val socket = ServerSocket(
                        0,
                        ACCEPT_BACKLOG,
                        InetAddress.getByName(LOOPBACK_HOST)
                    )
                    serverSocket = socket
                    dohResolver = newDoh
                    strictMode = strict
                    running = true

                    val thread = Thread({ acceptLoop(socket) }, "SecureDnsProxy-Accept").apply {
                        isDaemon = true
                        start()
                    }
                    acceptThread = thread
                    socket.localPort
                }
            } catch (_: Exception) {
                stopLocked()
                -1
            }
        }
    }

    fun getPort(): Int {
        val socket = serverSocket ?: return -1
        return if (running && !socket.isClosed) socket.localPort else -1
    }

    fun stop() {
        synchronized(lifecycleLock) {
            stopLocked()
        }
    }

    private fun stopLocked() {
        running = false
        dohResolver = null

        closeQuietly(serverSocket)
        serverSocket = null

        acceptThread?.interrupt()
        acceptThread = null

        closeAllActiveSockets()

        workerExecutor?.shutdownNow()
        workerExecutor = null
        relayExecutor?.shutdownNow()
        relayExecutor = null

        try {
            bootstrapClient?.dispatcher?.cancelAll()
            bootstrapClient?.connectionPool?.evictAll()
            bootstrapClient?.dispatcher?.executorService?.shutdownNow()
        } catch (_: Exception) {}
        bootstrapClient = null

        try {
            dohCache?.close()
        } catch (_: Exception) {}
        dohCache = null
    }

    private fun clearCacheAndConnections() {
        try {
            dohCache?.evictAll()
        } catch (_: Exception) {}
        try {
            bootstrapClient?.dispatcher?.cancelAll()
            bootstrapClient?.connectionPool?.evictAll()
        } catch (_: Exception) {}
        closeAllActiveSockets()
    }

    private fun closeAllActiveSockets() {
        val iterator = activeSockets.iterator()
        while (iterator.hasNext()) {
            val socket = iterator.next()
            iterator.remove()
            closeQuietly(socket)
        }
    }

    private fun ensureBootstrapClient(): OkHttpClient {
        bootstrapClient?.let { return it }

        val cacheDir = File(context.cacheDir, DOH_CACHE_DIR)
        val cache = try {
            Cache(cacheDir, DOH_CACHE_SIZE_BYTES)
        } catch (_: Exception) {
            null
        }
        dohCache = cache

        val dispatcher = Dispatcher(
            Executors.newFixedThreadPool(8, daemonThreadFactory("SecureDnsProxy-DoH"))
        ).apply {
            maxRequests = 32
            maxRequestsPerHost = 16
        }

        val builder = OkHttpClient.Builder()
            .dispatcher(dispatcher)
            .connectionPool(ConnectionPool(8, 30, TimeUnit.SECONDS))
            .connectTimeout(5, TimeUnit.SECONDS)
            .readTimeout(5, TimeUnit.SECONDS)
            .writeTimeout(5, TimeUnit.SECONDS)
            .callTimeout(8, TimeUnit.SECONDS)
            .retryOnConnectionFailure(true)

        if (cache != null) {
            builder.cache(cache)
        }

        val client = builder.build()
        bootstrapClient = client
        return client
    }

    private fun ensureExecutors() {
        if (workerExecutor == null || workerExecutor?.isShutdown == true) {
            workerExecutor = ThreadPoolExecutor(
                0,
                MAX_WORKERS,
                30L,
                TimeUnit.SECONDS,
                SynchronousQueue(),
                daemonThreadFactory("SecureDnsProxy-W")
            )
        }
        if (relayExecutor == null || relayExecutor?.isShutdown == true) {
            relayExecutor = ThreadPoolExecutor(
                0,
                MAX_RELAYS,
                30L,
                TimeUnit.SECONDS,
                SynchronousQueue(),
                daemonThreadFactory("SecureDnsProxy-R")
            )
        }
    }

    private fun daemonThreadFactory(prefix: String): ThreadFactory {
        val counter = AtomicInteger(1)
        return ThreadFactory { runnable ->
            Thread(runnable, "$prefix-${counter.getAndIncrement()}").apply {
                isDaemon = true
            }
        }
    }

    private fun buildDohResolver(client: OkHttpClient, urlStr: String): DnsOverHttps {
        val httpUrl = urlStr.toHttpUrlOrNull()
            ?: throw IllegalArgumentException("Invalid DoH URL")

        val builder = DnsOverHttps.Builder()
            .client(client)
            .url(httpUrl)
            .post(false) // GET allows OkHttp Cache to honor RFC 8484 Cache-Control TTL
            .includeIPv6(true)
            .resolvePrivateAddresses(false)

        val bootstrapIps = BOOTSTRAP_HOSTS[httpUrl.host.lowercase(Locale.US)]
        if (!bootstrapIps.isNullOrEmpty()) {
            val addresses = mutableListOf<InetAddress>()
            for (ip in bootstrapIps) {
                try {
                    addresses.add(InetAddress.getByName(ip))
                } catch (_: Exception) {}
            }
            if (addresses.isNotEmpty()) {
                builder.bootstrapDnsHosts(addresses)
            }
        }

        return builder.build()
    }

    private fun acceptLoop(socket: ServerSocket) {
        while (running && !socket.isClosed) {
            val clientSocket = try {
                socket.accept()
            } catch (_: IOException) {
                break
            }

            val pool = workerExecutor
            if (pool == null || pool.isShutdown) {
                closeQuietly(clientSocket)
                break
            }

            try {
                activeSockets.add(clientSocket)
                pool.execute {
                    handleClient(clientSocket)
                }
            } catch (_: RejectedExecutionException) {
                activeSockets.remove(clientSocket)
                sendErrorResponse(clientSocket, 503, "Service Unavailable")
                closeQuietly(clientSocket)
            }
        }
    }

    private fun handleClient(clientSocket: Socket) {
        try {
            clientSocket.soTimeout = HEADER_READ_TIMEOUT_MS
            clientSocket.tcpNoDelay = true

            val input = BufferedInputStream(clientSocket.getInputStream(), BUFFER_SIZE)
            val output = clientSocket.getOutputStream()

            val requestLine = readAsciiLine(input, MAX_LINE_BYTES) ?: return
            if (requestLine.isEmpty()) return

            val parts = requestLine.split(' ')
            if (parts.size != 3) {
                sendError(output, 400, "Bad Request")
                return
            }

            val method = parts[0].trim()
            val target = parts[1].trim()
            val version = parts[2].trim()

            if (!version.startsWith("HTTP/1.")) {
                sendError(output, 505, "HTTP Version Not Supported")
                return
            }

            val headers = mutableListOf<Pair<String, String>>()
            var totalHeaderBytes = 0
            while (true) {
                val line = readAsciiLine(input, MAX_LINE_BYTES) ?: return
                if (line.isEmpty()) break
                totalHeaderBytes += line.length
                if (totalHeaderBytes > MAX_HEADER_BYTES || headers.size >= MAX_HEADERS) {
                    sendError(output, 431, "Request Header Fields Too Large")
                    return
                }
                val colonIdx = line.indexOf(':')
                if (colonIdx <= 0) {
                    sendError(output, 400, "Bad Request")
                    return
                }
                val name = line.substring(0, colonIdx).trim()
                val value = line.substring(colonIdx + 1).trim()
                headers.add(name to value)
            }

            if (method.equals("CONNECT", ignoreCase = true)) {
                handleConnectTunnel(clientSocket, input, output, target)
            } else {
                handlePlainHttp(clientSocket, input, output, method, target, version, headers)
            }
        } catch (_: BadRequestException) {
            sendErrorResponse(clientSocket, 400, "Bad Request")
        } catch (_: SocketTimeoutException) {
            // Close timed-out client quietly
        } catch (_: IOException) {
            // Client disconnected or reset
        } finally {
            activeSockets.remove(clientSocket)
            closeQuietly(clientSocket)
        }
    }

    private fun handleConnectTunnel(
        clientSocket: Socket,
        clientIn: InputStream,
        clientOut: OutputStream,
        target: String
    ) {
        val parsed = parseHostPort(target, 443)
        if (parsed == null) {
            sendError(clientOut, 400, "Bad Request")
            return
        }

        val (host, port) = parsed
        val remoteSocket = connectWithDns(host, port, clientOut) ?: return
        try {
            clientSocket.soTimeout = IDLE_TIMEOUT_MS
            remoteSocket.soTimeout = IDLE_TIMEOUT_MS

            clientOut.write("HTTP/1.1 200 Connection Established\r\n\r\n".toByteArray(StandardCharsets.US_ASCII))
            clientOut.flush()

            relayBidirectional(clientSocket, clientIn, clientOut, remoteSocket)
        } catch (_: IOException) {
            // Connection closed or timed out
        } finally {
            activeSockets.remove(remoteSocket)
            closeQuietly(remoteSocket)
        }
    }

    private fun handlePlainHttp(
        clientSocket: Socket,
        clientIn: InputStream,
        clientOut: OutputStream,
        method: String,
        target: String,
        version: String,
        headers: List<Pair<String, String>>
    ) {
        val uri = parseHttpAbsoluteUri(target)
        if (uri == null) {
            sendError(clientOut, 400, "Bad Request")
            return
        }

        val (host, port, pathAndQuery) = uri
        val isUpgrade = headers.any { it.first.equals("Upgrade", ignoreCase = true) }

        val remoteSocket = connectWithDns(host, port, clientOut) ?: return
        try {
            clientSocket.soTimeout = IDLE_TIMEOUT_MS
            remoteSocket.soTimeout = IDLE_TIMEOUT_MS

            val remoteOut = remoteSocket.getOutputStream()
            val headerBuilder = StringBuilder(256)
            headerBuilder.append(method).append(' ').append(pathAndQuery).append(' ').append(version).append("\r\n")

            var hasHostHeader = false
            for ((name, value) in headers) {
                if (name.equals("Proxy-Connection", ignoreCase = true) ||
                    name.equals("Proxy-Authorization", ignoreCase = true) ||
                    name.equals("Keep-Alive", ignoreCase = true) ||
                    name.equals("Connection", ignoreCase = true)
                ) {
                    continue
                }
                if (name.equals("Host", ignoreCase = true)) {
                    hasHostHeader = true
                }
                headerBuilder.append(name).append(": ").append(value).append("\r\n")
            }

            if (!hasHostHeader) {
                val formattedHost = if (host.contains(':')) "[$host]" else host
                val hostValue = if (port == 80) formattedHost else "$formattedHost:$port"
                headerBuilder.append("Host: ").append(hostValue).append("\r\n")
            }

            if (isUpgrade) {
                headerBuilder.append("Connection: Upgrade\r\n")
            } else {
                headerBuilder.append("Connection: close\r\n")
            }
            headerBuilder.append("\r\n")

            remoteOut.write(headerBuilder.toString().toByteArray(StandardCharsets.ISO_8859_1))
            remoteOut.flush()

            if (isUpgrade) {
                relayBidirectional(clientSocket, clientIn, clientOut, remoteSocket)
            } else {
                val pool = relayExecutor
                if (pool == null || pool.isShutdown) {
                    sendError(clientOut, 503, "Service Unavailable")
                    return
                }
                try {
                    pool.execute {
                        try {
                            copyStream(clientIn, remoteOut)
                            try {
                                remoteSocket.shutdownOutput()
                            } catch (_: IOException) {}
                        } catch (_: IOException) {}
                    }
                } catch (_: RejectedExecutionException) {
                    sendError(clientOut, 503, "Service Unavailable")
                    return
                }
                // Response stream finishes when remote closes due to Connection: close
                copyStream(remoteSocket.getInputStream(), clientOut)
            }
        } catch (_: IOException) {
            // Connection closed or timed out
        } finally {
            activeSockets.remove(remoteSocket)
            closeQuietly(remoteSocket)
        }
    }

    private fun relayBidirectional(
        clientSocket: Socket,
        clientIn: InputStream,
        clientOut: OutputStream,
        remoteSocket: Socket
    ) {
        val pool = relayExecutor
        if (pool == null || pool.isShutdown) {
            sendError(clientOut, 503, "Service Unavailable")
            return
        }

        val remoteIn = remoteSocket.getInputStream()
        val remoteOut = remoteSocket.getOutputStream()

        val future = try {
            pool.submit(Runnable {
                try {
                    copyStream(remoteIn, clientOut)
                    try {
                        clientSocket.shutdownOutput()
                    } catch (_: IOException) {}
                } catch (_: IOException) {
                    closeQuietly(clientSocket)
                    closeQuietly(remoteSocket)
                }
            })
        } catch (_: RejectedExecutionException) {
            sendError(clientOut, 503, "Service Unavailable")
            return
        }

        try {
            copyStream(clientIn, remoteOut)
            try {
                remoteSocket.shutdownOutput()
            } catch (_: IOException) {}
        } catch (_: IOException) {
            closeQuietly(clientSocket)
            closeQuietly(remoteSocket)
        }

        try {
            future.get()
        } catch (_: Exception) {
            future.cancel(true)
        }
    }

    private fun copyStream(input: InputStream, output: OutputStream) {
        val buffer = ByteArray(BUFFER_SIZE)
        while (running) {
            val read = input.read(buffer)
            if (read == -1) break
            output.write(buffer, 0, read)
            output.flush()
        }
    }

    private fun connectWithDns(host: String, port: Int, clientOut: OutputStream): Socket? {
        if (port !in 1..65535 || host.isBlank()) {
            sendError(clientOut, 400, "Bad Request")
            return null
        }

        val addresses = try {
            resolveAllowedAddresses(host)
        } catch (_: BlockedAddressException) {
            sendError(clientOut, 403, "Forbidden")
            return null
        } catch (_: Exception) {
            sendError(clientOut, 502, "Bad Gateway")
            return null
        }

        for (addr in addresses) {
            if (!running) break
            if (isBlockedAddress(addr)) continue
            val socket = Socket()
            try {
                activeSockets.add(socket)
                socket.tcpNoDelay = true
                socket.connect(InetSocketAddress(addr, port), CONNECT_TIMEOUT_MS)
                return socket
            } catch (_: IOException) {
                activeSockets.remove(socket)
                closeQuietly(socket)
            }
        }

        sendError(clientOut, 502, "Bad Gateway")
        return null
    }

    private fun resolveAllowedAddresses(rawHost: String): List<InetAddress> {
        val host = rawHost.trim().removePrefix("[").removeSuffix("]")
        val lower = host.lowercase(Locale.US)
        if (lower.isEmpty() || lower == "localhost" || lower.endsWith(".localhost") || lower.contains('%')) {
            throw BlockedAddressException()
        }

        if (isIpLiteral(host)) {
            val literalAddr = try {
                InetAddress.getByName(host)
            } catch (_: UnknownHostException) {
                throw BadRequestException()
            }
            if (isBlockedAddress(literalAddr)) {
                throw BlockedAddressException()
            }
            return listOf(literalAddr)
        }

        val resolver = dohResolver ?: throw UnknownHostException("DoH resolver not configured")
        val strict = strictMode

        return try {
            val resolved = resolver.lookup(host)
            if (resolved.isEmpty()) {
                throw UnknownHostException("No addresses returned")
            }
            val allowed = resolved.filterNot { isBlockedAddress(it) }
            if (allowed.isEmpty()) {
                // Never fall back to system DNS when a domain resolves exclusively to private/loopback IPs
                throw BlockedAddressException()
            }
            allowed
        } catch (e: BlockedAddressException) {
            throw e
        } catch (e: Exception) {
            if (strict) {
                throw UnknownHostException("Strict DoH lookup failed")
            }
            val systemResolved = Dns.SYSTEM.lookup(host)
            if (systemResolved.isEmpty()) {
                throw UnknownHostException("System DNS returned no addresses")
            }
            val allowed = systemResolved.filterNot { isBlockedAddress(it) }
            if (allowed.isEmpty()) {
                throw BlockedAddressException()
            }
            allowed
        }
    }

    private fun isIpLiteral(host: String): Boolean {
        if (host.contains(':')) {
            return host.all {
                it in '0'..'9' || it in 'a'..'f' || it in 'A'..'F' || it == ':' || it == '.'
            }
        }
        val parts = host.split('.')
        if (parts.size != 4) return false
        return parts.all { part ->
            part.isNotEmpty() && part.length <= 3 && part.all { it.isDigit() } &&
                (part.toIntOrNull() in 0..255)
        }
    }

    private fun isBlockedAddress(addr: InetAddress): Boolean {
        if (addr.isAnyLocalAddress ||
            addr.isLoopbackAddress ||
            addr.isLinkLocalAddress ||
            addr.isSiteLocalAddress ||
            addr.isMulticastAddress
        ) {
            return true
        }

        val bytes = addr.address
        if (addr is Inet4Address && bytes.size == 4) {
            return isBlockedIpv4(
                bytes[0].toInt() and 0xFF,
                bytes[1].toInt() and 0xFF
            )
        }

        if (addr is Inet6Address && bytes.size == 16) {
            // Check IPv4-mapped IPv6 addresses (::ffff:a.b.c.d)
            var isV4Mapped = true
            for (i in 0..9) {
                if (bytes[i].toInt() != 0) {
                    isV4Mapped = false
                    break
                }
            }
            if (isV4Mapped && (bytes[10].toInt() and 0xFF) == 0xFF && (bytes[11].toInt() and 0xFF) == 0xFF) {
                return isBlockedIpv4(
                    bytes[12].toInt() and 0xFF,
                    bytes[13].toInt() and 0xFF
                )
            }

            val b0 = bytes[0].toInt() and 0xFF
            val b1 = bytes[1].toInt() and 0xFF
            // Unique Local Address fc00::/7
            if ((b0 and 0xFE) == 0xFC) return true
            // Link-local fe80::/10
            if (b0 == 0xFE && (b1 and 0xC0) == 0x80) return true
        }

        return false
    }

    private fun isBlockedIpv4(b0: Int, b1: Int): Boolean {
        if (b0 == 0) return true                         // 0.0.0.0/8
        if (b0 == 10) return true                        // 10.0.0.0/8
        if (b0 == 100 && b1 in 64..127) return true      // 100.64.0.0/10 (CGNAT)
        if (b0 == 127) return true                       // 127.0.0.0/8 (loopback)
        if (b0 == 169 && b1 == 254) return true          // 169.254.0.0/16 (link-local)
        if (b0 == 172 && b1 in 16..31) return true       // 172.16.0.0/12
        if (b0 == 192 && b1 == 168) return true          // 192.168.0.0/16
        if (b0 == 198 && b1 in 18..19) return true       // 198.18.0.0/15 (benchmarking)
        if (b0 >= 224) return true                       // 224.0.0.0/4 multicast & 240.0.0.0/4 reserved
        return false
    }

    private fun parseHostPort(authorityRaw: String, defaultPort: Int): Pair<String, Int>? {
        val cleaned = authorityRaw.trim()
        if (cleaned.isEmpty()) return null
        val withoutUserInfo = if (cleaned.contains('@')) cleaned.substringAfterLast('@') else cleaned
        if (withoutUserInfo.isEmpty()) return null

        return if (withoutUserInfo.startsWith('[')) {
            val closeIdx = withoutUserInfo.indexOf(']')
            if (closeIdx <= 1) return null
            val host = withoutUserInfo.substring(1, closeIdx)
            val rest = withoutUserInfo.substring(closeIdx + 1)
            val port = if (rest.isEmpty()) {
                defaultPort
            } else if (rest.startsWith(':')) {
                rest.substring(1).toIntOrNull() ?: return null
            } else {
                return null
            }
            if (port !in 1..65535) null else host to port
        } else {
            val colonIdx = withoutUserInfo.lastIndexOf(':')
            if (colonIdx > 0) {
                val host = withoutUserInfo.substring(0, colonIdx)
                val port = withoutUserInfo.substring(colonIdx + 1).toIntOrNull() ?: return null
                if (host.isEmpty() || host.contains(':') || port !in 1..65535) null else host to port
            } else {
                if (withoutUserInfo.contains(':')) null else withoutUserInfo to defaultPort
            }
        }
    }

    private fun parseHttpAbsoluteUri(target: String): Triple<String, Int, String>? {
        if (!target.regionMatches(0, "http://", 0, 7, ignoreCase = true)) {
            return null
        }
        val withoutScheme = target.substring(7)
        val fragIdx = withoutScheme.indexOf('#')
        val clean = if (fragIdx >= 0) withoutScheme.substring(0, fragIdx) else withoutScheme

        val slashIdx = clean.indexOf('/')
        val queryIdx = clean.indexOf('?')
        val boundaryIdx = when {
            slashIdx >= 0 && queryIdx >= 0 -> minOf(slashIdx, queryIdx)
            slashIdx >= 0 -> slashIdx
            queryIdx >= 0 -> queryIdx
            else -> -1
        }

        val authority = if (boundaryIdx >= 0) clean.substring(0, boundaryIdx) else clean
        val rawPath = if (boundaryIdx >= 0) clean.substring(boundaryIdx) else "/"
        val pathAndQuery = if (rawPath.startsWith('?')) "/$rawPath" else rawPath

        val (host, port) = parseHostPort(authority, 80) ?: return null
        return Triple(host, port, pathAndQuery)
    }

    private fun readAsciiLine(input: InputStream, maxBytes: Int): String? {
        val out = ByteArrayOutputStream(128)
        while (true) {
            val b = input.read()
            if (b == -1) {
                return if (out.size() == 0) null else out.toString(StandardCharsets.ISO_8859_1.name())
            }
            if (b == '\n'.code) {
                break
            }
            if (b != '\r'.code) {
                if (out.size() >= maxBytes) {
                    throw BadRequestException()
                }
                out.write(b)
            }
        }
        return out.toString(StandardCharsets.ISO_8859_1.name())
    }

    private fun sendError(output: OutputStream, statusCode: Int, reason: String) {
        try {
            val response = "HTTP/1.1 $statusCode $reason\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            output.write(response.toByteArray(StandardCharsets.US_ASCII))
            output.flush()
        } catch (_: IOException) {}
    }

    private fun sendErrorResponse(socket: Socket, statusCode: Int, reason: String) {
        try {
            sendError(socket.getOutputStream(), statusCode, reason)
        } catch (_: IOException) {}
    }

    private fun closeQuietly(closeable: Closeable?) {
        if (closeable == null) return
        try {
            closeable.close()
        } catch (_: Exception) {}
    }
}
