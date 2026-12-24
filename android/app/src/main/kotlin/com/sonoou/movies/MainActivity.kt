package com.sonoou.movies

import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.hardware.display.DisplayManager
import android.media.audiofx.LoudnessEnhancer
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Display
import android.view.OrientationEventListener
import android.view.Surface
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewFeature
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

import com.sonoou.movies.adblock.*

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.sonoou.movies/adblock"
    private var methodChannel: MethodChannel? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null

    private val blockingStats = BlockingStats()
    private val adBlockEngine = AdBlockEngine(blockingStats)
    private val popupController = PopupController(adBlockEngine, blockingStats)
    private val redirectCompatibilityManager = RedirectCompatibilityManager()
    private val externalNavigationController by lazy { ExternalNavigationController(applicationContext, blockingStats) }
    private val navigationController by lazy {
        NavigationController(
            applicationContext,
            adBlockEngine,
            popupController,
            redirectCompatibilityManager,
            externalNavigationController,
            blockingStats
        )
    }

    private var orientationEventListener: OrientationEventListener? = null
    private var lastPhysicalBucket = -1
    private var displayManager: DisplayManager? = null
    private var displayListener: DisplayManager.DisplayListener? = null
    private var lastDisplayRotation = -1
    private var immersiveActive = true
    private val secureDnsProxy by lazy { SecureDnsProxy(applicationContext) }
    private val secureDnsExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "SecureDnsControl").apply { isDaemon = true }
    }
    private val devicePolicyManager by lazy {
        getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
    }
    private val adminComponent by lazy {
        ComponentName(this, ScreenLockAdminReceiver::class.java)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val params = window.attributes
            params.layoutInDisplayCutoutMode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            } else {
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
            window.attributes = params
        }

        // One-time cleanup for legacy Device Admin installs; ScreenLockAdminReceiver,
        // res/xml/device_admin.xml, and the AndroidManifest receiver entry can be deleted in a later release.
        try {
            if (devicePolicyManager.isAdminActive(adminComponent)) {
                devicePolicyManager.removeActiveAdmin(adminComponent)
            }
        } catch (_: Exception) {}
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && immersiveActive) {
            enableImmersiveMode()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Force maximum display refresh rate natively on launch (120Hz / 90Hz / 144Hz)
        setRefreshRate("MAX")

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getBlockedStats" -> {
                    result.success(blockingStats.toMap())
                }

                "evaluateNavigation" -> {
                    val targetUrl = call.argument<String>("targetUrl") ?: ""
                    val isMainFrame = call.argument<Boolean>("isMainFrame") ?: true
                    val isUserGesture = call.argument<Boolean>("isUserGesture") ?: false

                    val decision = navigationController.evaluateNavigation(targetUrl, isMainFrame, isUserGesture)
                    result.success(mapOf(
                        "allowed" to decision.allowed,
                        "reason" to decision.reason,
                        "action" to decision.action.name
                    ))
                }

                "evaluatePopup" -> {
                    val targetUrl = call.argument<String>("targetUrl") ?: ""
                    val sourceUrl = call.argument<String>("sourceUrl") ?: ""

                    val allowed = popupController.evaluatePopup(targetUrl, sourceUrl)
                    result.success(mapOf(
                        "allowed" to allowed,
                        "reason" to if (allowed) "ALLOWED" else "BLOCKED"
                    ))
                }

                "registerUserGesture" -> {
                    popupController.onUserInteraction()
                    result.success(true)
                }

                "setPopupPolicy" -> {
                    val policyStr = call.argument<String>("policy") ?: "ALLOW_USER_GESTURE"
                    try {
                        popupController.currentPolicy = PopupPolicy.valueOf(policyStr)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("INVALID_POLICY", "Unknown popup policy $policyStr", null)
                    }
                }

                "updateWhitelist" -> {
                    val domains = call.argument<List<String>>("domains") ?: emptyList()
                    adBlockEngine.setWhitelist(domains)
                    result.success(true)
                }

                "resetStats" -> {
                    blockingStats.reset()
                    result.success(true)
                }

                "onMainPageLoaded" -> {
                    val url = call.argument<String>("url") ?: ""
                    navigationController.onMainPageLoaded(url)
                    result.success(true)
                }

                "enableImmersiveMode" -> {
                    enableImmersiveMode()
                    result.success(true)
                }

                "disableImmersiveMode" -> {
                    disableImmersiveMode()
                    result.success(true)
                }

                "setRefreshRate" -> {
                    val fps = call.argument<String>("fps") ?: "MAX"
                    setRefreshRate(fps)
                    result.success(true)
                }

                "setVolumeBoost" -> {
                    val boostPercent = call.argument<Int>("boostPercent") ?: 100
                    // Convert 100%..400% into millibels (0..3000 mB / 0..+30dB max gain)
                    val targetGainMb = ((boostPercent - 100) * 10).coerceIn(0, 3000)
                    setVolumeBoostGain(targetGainMb)
                    result.success(true)
                }

                "setScreenBrightness" -> {
                    val levelArg = call.argument<Number>("level")?.toFloat() ?: -1.0f
                    runOnUiThread {
                        try {
                            val params = window.attributes
                            params.screenBrightness = if (levelArg >= 0.0f) {
                                levelArg.coerceIn(0.0f, 1.0f)
                            } else {
                                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                            }
                            window.attributes = params
                        } catch (e: Exception) {
                            e.printStackTrace()
                        }
                        result.success(true)
                    }
                }

                "getSystemBrightness" -> {
                    runOnUiThread {
                        val brightness = try {
                            val windowBrightness = window.attributes.screenBrightness
                            if (windowBrightness >= 0.0f) {
                                windowBrightness.toDouble().coerceIn(0.0, 1.0)
                            } else {
                                val raw = Settings.System.getInt(
                                    contentResolver,
                                    Settings.System.SCREEN_BRIGHTNESS
                                )
                                (raw / 255.0).coerceIn(0.0, 1.0)
                            }
                        } catch (_: Exception) {
                            0.5
                        }
                        result.success(brightness)
                    }
                }

                "getDisplayRotation" -> {
                    result.success(getCurrentDisplayRotation())
                }

                "isSecureDnsSupported" -> {
                    val supported = try {
                        WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)
                    } catch (_: Exception) {
                        false
                    }
                    result.success(supported)
                }

                "enableSecureDns", "updateSecureDns" -> {
                    val url = call.argument<String>("url")?.trim() ?: ""
                    val strict = call.argument<Boolean>("strict") ?: false
                    applySecureDns(url, strict, result)
                }

                "disableSecureDns" -> {
                    disableSecureDns(result)
                }

                else -> {
                    result.notImplemented()
                }
            }
        }

        // Send initial Display.rotation on startup and listen for display rotation changes (including 90<->270 flips)
        setupDisplayListener()

        // Enable 4-way physical accelerometer orientation tilt listener
        setupOrientationListener()
    }

    private fun setVolumeBoostGain(gainMb: Int) {
        runOnUiThread {
            try {
                if (loudnessEnhancer == null) {
                    loudnessEnhancer = LoudnessEnhancer(0)
                }
                loudnessEnhancer?.enabled = false
                if (gainMb > 0) {
                    loudnessEnhancer?.setTargetGain(gainMb)
                    loudnessEnhancer?.enabled = true
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    private fun applySecureDns(url: String, strict: Boolean, result: MethodChannel.Result) {
        val supported = try {
            WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)
        } catch (_: Exception) {
            false
        }
        if (!supported) {
            result.success(
                mapOf(
                    "ok" to false,
                    "supported" to false,
                    "port" to -1,
                    "error" to "UNSUPPORTED"
                )
            )
            return
        }

        if (!SecureDnsProxy.isValidDohUrl(url)) {
            result.success(
                mapOf(
                    "ok" to false,
                    "supported" to true,
                    "port" to -1,
                    "error" to "INVALID_URL"
                )
            )
            return
        }

        val replied = AtomicBoolean(false)
        fun replyOnce(payload: Map<String, Any>) {
            if (replied.compareAndSet(false, true)) {
                runOnUiThread {
                    result.success(payload)
                }
            }
        }

        secureDnsExecutor.execute {
            val port = secureDnsProxy.startOrReconfigure(url, strict)
            if (port <= 0) {
                runOnUiThread {
                    try {
                        ProxyController.getInstance().clearProxyOverride(
                            Executor { command -> runOnUiThread(command) },
                            Runnable {
                                replyOnce(
                                    mapOf(
                                        "ok" to false,
                                        "supported" to true,
                                        "port" to -1,
                                        "error" to "PROXY_START_FAILED"
                                    )
                                )
                            }
                        )
                    } catch (_: Exception) {
                        replyOnce(
                            mapOf(
                                "ok" to false,
                                "supported" to true,
                                "port" to -1,
                                "error" to "PROXY_START_FAILED"
                            )
                        )
                    }
                }
                return@execute
            }

            runOnUiThread {
                try {
                    val proxyConfig = ProxyConfig.Builder()
                        .addProxyRule("http://127.0.0.1:$port")
                        .build()
                    ProxyController.getInstance().setProxyOverride(
                        proxyConfig,
                        Executor { command -> runOnUiThread(command) },
                        Runnable {
                            replyOnce(
                                mapOf(
                                    "ok" to true,
                                    "supported" to true,
                                    "port" to port,
                                    "error" to ""
                                )
                            )
                        }
                    )
                } catch (_: Exception) {
                    secureDnsExecutor.execute { secureDnsProxy.stop() }
                    replyOnce(
                        mapOf(
                            "ok" to false,
                            "supported" to true,
                            "port" to -1,
                            "error" to "PROXY_OVERRIDE_FAILED"
                        )
                    )
                }
            }
        }
    }

    private fun disableSecureDns(result: MethodChannel.Result) {
        val replied = AtomicBoolean(false)
        fun finishStopAndReply() {
            secureDnsExecutor.execute {
                secureDnsProxy.stop()
                if (replied.compareAndSet(false, true)) {
                    runOnUiThread {
                        result.success(true)
                    }
                }
            }
        }

        val supported = try {
            WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)
        } catch (_: Exception) {
            false
        }

        if (supported) {
            runOnUiThread {
                try {
                    ProxyController.getInstance().clearProxyOverride(
                        Executor { command -> runOnUiThread(command) },
                        Runnable { finishStopAndReply() }
                    )
                } catch (_: Exception) {
                    finishStopAndReply()
                }
            }
        } else {
            finishStopAndReply()
        }
    }

    private fun getActivityDisplay(): Display? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display ?: displayManager?.getDisplay(Display.DEFAULT_DISPLAY)
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
        } catch (_: Exception) {
            try {
                displayManager?.getDisplay(Display.DEFAULT_DISPLAY)
            } catch (_: Exception) {
                null
            }
        }
    }

    private fun getCurrentDisplayRotation(): Int {
        return getActivityDisplay()?.rotation ?: Surface.ROTATION_0
    }

    private fun sendDisplayRotationIfChanged(force: Boolean = false) {
        val rotation = getCurrentDisplayRotation()
        if (force || rotation != lastDisplayRotation) {
            lastDisplayRotation = rotation
            runOnUiThread {
                methodChannel?.invokeMethod(
                    "onDisplayRotation",
                    mapOf("rotation" to rotation)
                )
            }
        }
    }

    private fun setupDisplayListener() {
        try {
            displayListener?.let { existing ->
                displayManager?.unregisterDisplayListener(existing)
            }
            val manager = getSystemService(Context.DISPLAY_SERVICE) as? DisplayManager
            displayManager = manager
            if (manager == null) return

            val mainHandler = Handler(Looper.getMainLooper())
            val listener = object : DisplayManager.DisplayListener {
                override fun onDisplayAdded(displayId: Int) {}

                override fun onDisplayRemoved(displayId: Int) {}

                override fun onDisplayChanged(displayId: Int) {
                    val activeDisplayId = getActivityDisplay()?.displayId ?: Display.DEFAULT_DISPLAY
                    if (displayId == Display.DEFAULT_DISPLAY || displayId == activeDisplayId) {
                        sendDisplayRotationIfChanged()
                    }
                }
            }
            displayListener = listener
            manager.registerDisplayListener(listener, mainHandler)
            mainHandler.post {
                sendDisplayRotationIfChanged(force = true)
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun setupOrientationListener() {
        try {
            orientationEventListener = object : OrientationEventListener(applicationContext) {
                override fun onOrientationChanged(orientation: Int) {
                    if (orientation == ORIENTATION_UNKNOWN) return

                    // Map accelerometer tilt to 4 distinct physical directions (0, 90, 180, 270 degrees)
                    val currentBucket = when (orientation) {
                        in 45..135 -> 1   // Landscape Right / Reverse Landscape (90 deg)
                        in 135..225 -> 2  // Portrait Down / Reverse Portrait - Upside Down (180 deg)
                        in 225..315 -> 3  // Landscape Left (270 deg)
                        else -> 0         // Portrait Up (0 deg)
                    }

                    if (lastPhysicalBucket != -1 && lastPhysicalBucket != currentBucket) {
                        val targetStr = when (currentBucket) {
                            1 -> "LANDSCAPE_RIGHT"
                            2 -> "PORTRAIT_DOWN"
                            3 -> "LANDSCAPE_LEFT"
                            else -> "PORTRAIT_UP"
                        }

                        runOnUiThread {
                            methodChannel?.invokeMethod(
                                "onPhysicalTilt",
                                mapOf("targetOrientation" to targetStr)
                            )
                        }
                    }
                    lastPhysicalBucket = currentBucket
                }
            }
            if (orientationEventListener?.canDetectOrientation() == true) {
                orientationEventListener?.enable()
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun setRefreshRate(fps: String) {
        runOnUiThread {
            try {
                val display: Display? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    display
                } else {
                    @Suppress("DEPRECATION")
                    windowManager.defaultDisplay
                }

                val modes = display?.supportedModes ?: emptyArray()
                var maxHz = 60f
                for (mode in modes) {
                    if (mode.refreshRate > maxHz) {
                        maxHz = mode.refreshRate
                    }
                }

                val targetHz = if (fps == "MAX" || fps == "AUTO") {
                    maxHz
                } else {
                    fps.toFloatOrNull() ?: maxHz
                }

                val params = window.attributes

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    var targetMode: Display.Mode? = null
                    var minDiff = Float.MAX_VALUE
                    for (mode in modes) {
                        val diff = Math.abs(mode.refreshRate - targetHz)
                        if (diff < minDiff) {
                            minDiff = diff
                            targetMode = mode
                        }
                    }
                    if (targetMode != null) {
                        params.preferredDisplayModeId = targetMode.modeId
                    }
                    params.preferredRefreshRate = targetHz
                }

                try {
                    val setMinMethod = params.javaClass.getMethod("setPreferredMinDisplayRefreshRate", Float::class.javaPrimitiveType)
                    setMinMethod.invoke(params, targetHz)
                } catch (e: Exception) {}

                try {
                    val setMaxMethod = params.javaClass.getMethod("setPreferredMaxDisplayRefreshRate", Float::class.javaPrimitiveType)
                    setMaxMethod.invoke(params, targetHz)
                } catch (e: Exception) {}

                window.attributes = params
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    private fun enableImmersiveMode() {
        immersiveActive = true
        runOnUiThread {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val controller = window.insetsController
                    if (controller != null) {
                        controller.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                        controller.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    } else {
                        window.decorView.post {
                            try {
                                window.insetsController?.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                                window.insetsController?.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                            } catch (e: Exception) {}
                        }
                    }
                } else {
                    @Suppress("DEPRECATION")
                    window.decorView.systemUiVisibility = (
                        View.SYSTEM_UI_FLAG_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    )
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    private fun disableImmersiveMode() {
        immersiveActive = false
        runOnUiThread {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    window.insetsController?.show(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                } else {
                    @Suppress("DEPRECATION")
                    window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_VISIBLE
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    override fun onDestroy() {
        try {
            secureDnsProxy.stop()
            secureDnsExecutor.shutdownNow()
        } catch (_: Exception) {}
        try {
            displayListener?.let { listener ->
                displayManager?.unregisterDisplayListener(listener)
            }
            displayListener = null
            displayManager = null
        } catch (e: Exception) {}
        try {
            loudnessEnhancer?.release()
            loudnessEnhancer = null
        } catch (e: Exception) {}
        orientationEventListener?.disable()
        super.onDestroy()
    }
}
