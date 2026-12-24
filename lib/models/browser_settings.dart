import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'browser_config.dart';
import '../services/native_adblock_bridge.dart';

/// Independent background isolate parser: guarantees 0% UI lag or frame drops
List<String> _parseAllowlistInBackground(String rawContent) {
  final List<String> list = [];
  final lines = rawContent.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'));
  for (final rawLine in lines) {
    String line = rawLine.trim().toLowerCase();
    if (line.isEmpty || line.startsWith('#')) continue;
    line = line.replaceFirst(RegExp(r'^https?://'), '');
    while (line.endsWith('/')) {
      line = line.substring(0, line.length - 1);
    }
    line = line.trim();
    if (line.isNotEmpty && !list.contains(line)) {
      list.add(line);
    }
  }
  return list;
}

class BrowserSettings extends ChangeNotifier {
  static const String _keyJsEnabled = 'js_enabled';
  static const String _keyAdBlockEnabled = 'adblock_enabled';
  static const String _keyHomepage = 'homepage_url';
  static const String _keyAllowedDomains = 'allowed_domains';
  static const String _keyPerSiteAdAllowed = 'persite_ad_allowed_';
  static const String _keyPopupPolicy = 'popup_policy';
  static const String _keyHideBarsInLandscape = 'hide_bars_in_landscape';
  static const String _keyAutoHideSystemUi = 'auto_hide_system_ui';
  static const String _keyAutoHideDelaySeconds = 'auto_hide_delay_seconds';
  static const String _keyFpsOption = 'fps_option';
  static const String _keyFabSize = 'fab_size';
  static const String _keyAppAutoRotate = 'app_auto_rotate';
  static const String _keyRotationBtnSize = 'rotation_btn_size';
  static const String _keyVolumeBtnSize = 'volume_btn_size';
  static const String _keyFabOpacity = 'fab_opacity';
  static const String _keyRotationBtnOpacity = 'rotation_btn_opacity';
  static const String _keyVolumeBtnOpacity = 'volume_btn_opacity';
  static const String _keyVolumeSliderOpacity = 'volume_slider_opacity';
  static const String _keyVolumeSliderMode = 'volume_slider_mode';
  static const String _keyVolumeSliderAutoDelay = 'volume_slider_auto_delay';
  static const String _keyVolumeControlMode = 'volume_control_mode';
  static const String _keyMenuControlMode = 'menu_control_mode';
  static const String _keyVolumeBoost = 'volume_boost';
  static const String _keyDesktopMode = 'desktop_mode';
  static const String _keyDomainVisitCounts = 'domain_visit_counts';
  static const String _keySecureDnsEnabled = 'secure_dns_enabled';
  static const String _keySecureDnsProvider = 'secure_dns_provider';
  static const String _keySecureDnsCustomUrl = 'secure_dns_custom_url';
  static const String _keySecureDnsMode = 'secure_dns_mode';

  static const Map<String, String> secureDnsProviderUrls = {
    'CLOUDFLARE': 'https://cloudflare-dns.com/dns-query',
    'GOOGLE': 'https://dns.google/dns-query',
    'ADGUARD': 'https://dns.adguard-dns.com/dns-query',
  };

  static bool isValidDohUrl(String rawUrl) {
    final String trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return false;
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == 'https' &&
        uri.hasAuthority &&
        uri.host.trim().isNotEmpty;
  }

  Map<String, int> _domainVisitCounts = {};

  bool _javaScriptEnabled = true;
  bool _adBlockerEnabled = true;
  bool _desktopMode = false;
  String _homepageUrl = BrowserConfig.defaultHomepage;
  List<String> _allowedDomains = List.from(BrowserConfig.defaultAllowlist);
  String _popupPolicy = 'ALLOW_USER_GESTURE';
  bool _isInitialized = false;

  bool _hideBarsInLandscape = true;
  bool _autoHideSystemUi = true;
  int _autoHideDelaySeconds = 5;
  String _fpsOption = 'MAX';
  double _fabSize = 46.0;
  bool _appAutoRotate = false;
  double _rotationBtnSize = 46.0;
  double _volumeBtnSize = 46.0;
  double _fabOpacity = 0.9;
  double _rotationBtnOpacity = 0.95;
  double _volumeBtnOpacity = 0.9;
  double _volumeSliderOpacity = 0.95;
  String _volumeSliderMode = 'AUTO';
  int _volumeSliderAutoDelay = 5;
  String _volumeControlMode = 'SLIDER';
  String _menuControlMode = 'NORMAL';
  int _volumeBoost = 100;

  // Secure DNS (DoH) State
  bool _secureDnsEnabled = false;
  String _secureDnsProvider = 'CLOUDFLARE';
  String _secureDnsCustomUrl = '';
  String _secureDnsMode = 'AUTO';
  bool _secureDnsSupported = true;
  bool _secureDnsActive = false;
  String? _secureDnsError;
  int _secureDnsRevision = 0;
  int _secureDnsRequestSeq = 0;

  // Kill App / Sleep Timer State
  Timer? _killAppTimer;
  int _killAppTotalSeconds = 0;
  int _killAppRemainingSeconds = 0;
  int? _selectedKillAppMinutes;

  Map<String, int> _blockedStats = {
    'ads': 0,
    'trackers': 0,
    'popups': 0,
    'redirects': 0,
    'externalIntents': 0,
  };

  static const Map<String, String> _noCacheHeaders = {
    'Cache-Control': 'no-cache, no-store, max-age=0, must-revalidate',
    'Pragma': 'no-cache',
    'Expires': '0',
  };

  final Map<String, bool> _perSiteAdAllowedMap = {};
  bool _isFetchingAllowlist = false;
  int _allowlistFetchId = 0;
  Future<bool>? _activeAllowlistFetch;

  bool get javaScriptEnabled => _javaScriptEnabled;
  bool get adBlockerEnabled => _adBlockerEnabled;
  bool get desktopMode => _desktopMode;
  bool get isFetchingAllowlist => _isFetchingAllowlist;
  String get homepageUrl => _homepageUrl;
  List<String> get allowedDomains => List.unmodifiable(_allowedDomains);
  String get popupPolicy => _popupPolicy;
  bool get isInitialized => _isInitialized;
  bool get hideBarsInLandscape => _hideBarsInLandscape;
  bool get autoHideSystemUi => _autoHideSystemUi;
  int get autoHideDelaySeconds => _autoHideDelaySeconds;
  String get fpsOption => _fpsOption;
  double get fabSize => _fabSize;
  bool get appAutoRotate => _appAutoRotate;
  double get rotationBtnSize => _rotationBtnSize;
  double get volumeBtnSize => _volumeBtnSize;
  double get fabOpacity => _fabOpacity;
  double get rotationBtnOpacity => _rotationBtnOpacity;
  double get volumeBtnOpacity => _volumeBtnOpacity;
  double get volumeSliderOpacity => _volumeSliderOpacity;
  String get volumeSliderMode => _volumeSliderMode;
  int get volumeSliderAutoDelay => _volumeSliderAutoDelay;
  String get volumeControlMode => _volumeControlMode;
  String get menuControlMode => _menuControlMode;
  int get volumeBoost => _volumeBoost;
  bool get secureDnsEnabled => _secureDnsEnabled;
  String get secureDnsProvider => _secureDnsProvider;
  String get secureDnsCustomUrl => _secureDnsCustomUrl;
  String get secureDnsMode => _secureDnsMode;
  bool get secureDnsSupported => _secureDnsSupported;
  bool get secureDnsActive => _secureDnsActive;
  String? get secureDnsError => _secureDnsError;
  int get secureDnsRevision => _secureDnsRevision;
  bool get isSecureDnsBlocked =>
      _secureDnsEnabled &&
      _secureDnsMode == 'STRICT' &&
      _secureDnsSupported &&
      !_secureDnsActive;
  String get effectiveSecureDnsUrl {
    if (_secureDnsProvider == 'CUSTOM') {
      return _secureDnsCustomUrl.trim();
    }
    return secureDnsProviderUrls[_secureDnsProvider] ??
        secureDnsProviderUrls['CLOUDFLARE']!;
  }

  // Kill App Timer Getters
  bool get isKillTimerActive => _killAppRemainingSeconds > 0;
  int get killAppRemainingSeconds => _killAppRemainingSeconds;
  int get killAppTotalSeconds => _killAppTotalSeconds;
  int? get selectedKillAppMinutes => _selectedKillAppMinutes;

  double get killTimerProgress {
    if (_killAppTotalSeconds <= 0) return 0.0;
    return (_killAppRemainingSeconds / _killAppTotalSeconds).clamp(0.0, 1.0);
  }

  String get formattedKillTimerRemaining {
    if (_killAppRemainingSeconds <= 0) return '00:00';
    final int hours = _killAppRemainingSeconds ~/ 3600;
    final int minutes = (_killAppRemainingSeconds % 3600) ~/ 60;
    final int seconds = _killAppRemainingSeconds % 60;

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedShortKillTimer {
    if (_killAppRemainingSeconds <= 0) return '0s';
    final int hours = _killAppRemainingSeconds ~/ 3600;
    final int minutes = (_killAppRemainingSeconds % 3600) ~/ 60;
    final int seconds = _killAppRemainingSeconds % 60;

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    }
    return '${seconds}s';
  }

  Map<String, int> get blockedStats => Map.unmodifiable(_blockedStats);
  int get adCount => _blockedStats['ads']! + _blockedStats['popups']! + _blockedStats['redirects']!;

  BrowserSettings({bool loadOnInit = true}) {
    if (loadOnInit) {
      _loadSettings();
    }
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _javaScriptEnabled = prefs.getBool(_keyJsEnabled) ?? true;
      _adBlockerEnabled = prefs.getBool(_keyAdBlockEnabled) ?? true;
      _desktopMode = prefs.getBool(_keyDesktopMode) ?? false;
      _homepageUrl = prefs.getString(_keyHomepage) ?? BrowserConfig.defaultHomepage;
      _popupPolicy = prefs.getString(_keyPopupPolicy) ?? 'ALLOW_USER_GESTURE';

      _hideBarsInLandscape = prefs.getBool(_keyHideBarsInLandscape) ?? true;
      _autoHideSystemUi = prefs.getBool(_keyAutoHideSystemUi) ?? true;
      _autoHideDelaySeconds = prefs.getInt(_keyAutoHideDelaySeconds) ?? 5;
      _fpsOption = prefs.getString(_keyFpsOption) ?? 'MAX';
      _fabSize = prefs.getDouble(_keyFabSize) ?? 46.0;
      _appAutoRotate = prefs.getBool(_keyAppAutoRotate) ?? false;
      _rotationBtnSize = prefs.getDouble(_keyRotationBtnSize) ?? 46.0;
      _volumeBtnSize = prefs.getDouble(_keyVolumeBtnSize) ?? 46.0;
      _fabOpacity = prefs.getDouble(_keyFabOpacity) ?? 0.9;
      _rotationBtnOpacity = prefs.getDouble(_keyRotationBtnOpacity) ?? 0.95;
      _volumeBtnOpacity = prefs.getDouble(_keyVolumeBtnOpacity) ?? 0.9;
      _volumeSliderOpacity = prefs.getDouble(_keyVolumeSliderOpacity) ?? 0.95;
      _volumeSliderMode = prefs.getString(_keyVolumeSliderMode) ?? 'AUTO';
      _volumeSliderAutoDelay = prefs.getInt(_keyVolumeSliderAutoDelay) ?? 5;
      final String? savedControlMode = prefs.getString(_keyVolumeControlMode);
      _volumeControlMode =
          (savedControlMode == 'SLIDER' || savedControlMode == 'POSITION')
              ? savedControlMode!
              : 'SLIDER';
      final String? savedMenuMode = prefs.getString(_keyMenuControlMode);
      _menuControlMode =
          (savedMenuMode == 'BRIGHTNESS') ? 'BRIGHTNESS' : 'NORMAL';
      _volumeBoost = prefs.getInt(_keyVolumeBoost) ?? 100;

      _secureDnsEnabled = prefs.getBool(_keySecureDnsEnabled) ?? false;
      final String? savedDnsProvider = prefs.getString(_keySecureDnsProvider);
      _secureDnsProvider = (savedDnsProvider == 'CLOUDFLARE' ||
              savedDnsProvider == 'GOOGLE' ||
              savedDnsProvider == 'ADGUARD' ||
              savedDnsProvider == 'CUSTOM')
          ? savedDnsProvider!
          : 'CLOUDFLARE';
      _secureDnsCustomUrl = prefs.getString(_keySecureDnsCustomUrl) ?? '';
      final String? savedDnsMode = prefs.getString(_keySecureDnsMode);
      _secureDnsMode = (savedDnsMode == 'STRICT') ? 'STRICT' : 'AUTO';

      final countsStr = prefs.getString(_keyDomainVisitCounts);
      if (countsStr != null && countsStr.isNotEmpty) {
        try {
          final Map<String, dynamic> decoded = jsonDecode(countsStr);
          _domainVisitCounts = decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
        } catch (_) {}
      }

      final cachedDomains = prefs.getStringList(_keyAllowedDomains);
      if (cachedDomains != null && cachedDomains.isNotEmpty) {
        _allowedDomains = cachedDomains;
      } else {
        _allowedDomains = List.from(BrowserConfig.defaultAllowlist);
        await prefs.setStringList(_keyAllowedDomains, _allowedDomains);
      }

      await NativeAdblockBridge.updateWhitelist(_allowedDomains);
      await NativeAdblockBridge.setPopupPolicy(_popupPolicy);
      await NativeAdblockBridge.setRefreshRate(_fpsOption);
      await syncStatsFromNative();

      // Check WebView proxy-override support and enable Secure DNS BEFORE initial page load
      _secureDnsSupported = (!kIsWeb && Platform.isAndroid)
          ? await NativeAdblockBridge.isSecureDnsSupported()
          : false;
      if (_secureDnsEnabled && _secureDnsSupported) {
        await _applySecureDnsInternal(isUpdate: false, bumpRevision: false);
      } else {
        _secureDnsActive = false;
        _secureDnsError = null;
      }

      _isInitialized = true;
      notifyListeners();

      // Automatically fetch latest remote allowlist on startup in independent background isolate
      fetchRemoteAllowlist();
    } catch (e) {
      debugPrint('Error loading settings: $e');
    }
  }

  /// Fetches the latest remote allowlist on an independent isolate with 0% UI lag/freeze.
  /// Resolves the live main commit SHA first so CDN branch caches cannot return stale lists.
  Future<bool> fetchRemoteAllowlist({bool force = false, http.Client? client}) async {
    if (!force && _activeAllowlistFetch != null) {
      return await _activeAllowlistFetch!;
    }

    final int fetchId = ++_allowlistFetchId;
    _isFetchingAllowlist = true;
    notifyListeners();

    final Future<bool> fetchFuture = _performRemoteAllowlistFetch(fetchId, client: client);
    _activeAllowlistFetch = fetchFuture;
    return await fetchFuture;
  }

  Future<bool> _performRemoteAllowlistFetch(int fetchId, {http.Client? client}) async {
    final http.Client activeClient = client ?? http.Client();
    final String cacheBuster = DateTime.now().millisecondsSinceEpoch.toString();

    try {
      final String? rawBody = await _fetchAllowlistBodyUncached(activeClient, cacheBuster);
      if (rawBody == null || rawBody.trim().isEmpty) {
        return false;
      }

      // Parse on independent background isolate thread: guarantees 0 UI freeze
      final List<String> fetched = await compute(_parseAllowlistInBackground, rawBody);
      if (fetched.isEmpty || fetchId != _allowlistFetchId) {
        return false;
      }

      _allowedDomains = fetched;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_keyAllowedDomains, _allowedDomains);
      await NativeAdblockBridge.updateWhitelist(_allowedDomains);
      return true;
    } catch (e) {
      debugPrint('Error fetching remote allowlist: $e');
      return false;
    } finally {
      if (client == null) {
        activeClient.close();
      }
      if (fetchId == _allowlistFetchId) {
        _isFetchingAllowlist = false;
        _activeAllowlistFetch = null;
        notifyListeners();
      }
    }
  }

  /// Resolves the current HEAD commit SHA of `main` using uncached GitHub endpoints.
  Future<String?> _resolveLatestMainCommitSha(http.Client client, String cacheBuster) async {
    final List<({Uri uri, RegExp pattern})> shaSources = [
      (
        uri: Uri.parse(BrowserConfig.remoteGitRefsUrl),
        pattern: RegExp(r'([0-9a-f]{40})\s+refs/heads/main(?=\r|\n|$)', multiLine: true),
      ),
      (
        uri: Uri.parse('${BrowserConfig.remoteCommitsAtomUrl}?_=$cacheBuster'),
        pattern: RegExp(r'Grit::Commit/([0-9a-f]{40})'),
      ),
    ];

    for (final source in shaSources) {
      try {
        final response = await client
            .get(source.uri, headers: _noCacheHeaders)
            .timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final match = source.pattern.firstMatch(response.body);
          if (match != null) return match.group(1);
        }
      } catch (e) {
        debugPrint('Error resolving main commit SHA from ${source.uri.path}: $e');
      }
    }
    return null;
  }

  /// Fetches allowlist.txt bypassing CDN and proxy caches by pinning to the live commit SHA.
  Future<String?> _fetchAllowlistBodyUncached(http.Client client, String cacheBuster) async {
    final String? commitSha = await _resolveLatestMainCommitSha(client, cacheBuster);

    final List<({Uri uri, Map<String, String> headers})> candidates = [
      if (commitSha != null)
        (
          uri: Uri.parse('${BrowserConfig.remoteRawCommitBaseUrl}/$commitSha/allowlist.txt?_=$cacheBuster'),
          headers: _noCacheHeaders,
        ),
      (
        uri: Uri.parse('${BrowserConfig.remoteApiAllowlistUrl}&_=$cacheBuster'),
        headers: {..._noCacheHeaders, 'Accept': 'application/vnd.github.raw+json'},
      ),
      (
        uri: Uri.parse('${BrowserConfig.remoteAllowlistUrl}?_=$cacheBuster'),
        headers: _noCacheHeaders,
      ),
    ];

    for (final candidate in candidates) {
      try {
        final response = await client
            .get(candidate.uri, headers: candidate.headers)
            .timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          final String body = utf8.decode(response.bodyBytes, allowMalformed: true);
          if (body.trim().isNotEmpty) return body;
        }
      } catch (e) {
        debugPrint('Error fetching allowlist from ${candidate.uri.host}: $e');
      }
    }
    return null;
  }

  int getDomainVisitCount(String domain) {
    String clean = domain.trim().toLowerCase();
    if (clean.startsWith('www.')) clean = clean.substring(4);
    return _domainVisitCounts[clean] ?? 0;
  }

  Future<void> recordDomainVisit(String rawUrlOrDomain) async {
    if (rawUrlOrDomain.isEmpty) return;
    String host = rawUrlOrDomain.trim().toLowerCase();
    try {
      final uri = Uri.parse(host.contains('://') ? host : 'https://$host');
      if (uri.host.isNotEmpty) {
        host = uri.host.toLowerCase();
      }
    } catch (_) {}
    if (host.startsWith('www.')) {
      host = host.substring(4);
    }
    if (host.isEmpty) return;

    _domainVisitCounts[host] = (_domainVisitCounts[host] ?? 0) + 1;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDomainVisitCounts, jsonEncode(_domainVisitCounts));
  }

  Future<void> syncStatsFromNative() async {
    final stats = await NativeAdblockBridge.getBlockedStats();
    _blockedStats = stats;
    notifyListeners();
  }

  Future<void> setPopupPolicy(String policy) async {
    _popupPolicy = policy;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPopupPolicy, policy);
    await NativeAdblockBridge.setPopupPolicy(policy);
  }

  Future<void> toggleHideBarsInLandscape(bool enabled) async {
    _hideBarsInLandscape = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyHideBarsInLandscape, enabled);
  }

  Future<void> toggleAutoHideSystemUi(bool enabled) async {
    _autoHideSystemUi = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoHideSystemUi, enabled);
  }

  Future<void> setAutoHideDelaySeconds(int seconds) async {
    _autoHideDelaySeconds = seconds;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAutoHideDelaySeconds, seconds);
  }

  Future<void> setFpsOption(String option) async {
    _fpsOption = option;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyFpsOption, option);
    await NativeAdblockBridge.setRefreshRate(option);
  }

  Future<void> setFabSize(double size) async {
    _fabSize = size;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyFabSize, size);
  }

  Future<void> toggleAppAutoRotate(bool enabled) async {
    _appAutoRotate = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAppAutoRotate, enabled);
  }

  Future<void> setRotationBtnSize(double size) async {
    _rotationBtnSize = size;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyRotationBtnSize, size);
  }

  Future<void> setVolumeBtnSize(double size) async {
    _volumeBtnSize = size;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyVolumeBtnSize, size);
  }

  Future<void> setFabOpacity(double opacity) async {
    _fabOpacity = opacity;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyFabOpacity, opacity);
  }

  Future<void> setRotationBtnOpacity(double opacity) async {
    _rotationBtnOpacity = opacity;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyRotationBtnOpacity, opacity);
  }

  Future<void> setVolumeBtnOpacity(double opacity) async {
    _volumeBtnOpacity = opacity;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyVolumeBtnOpacity, opacity);
  }

  Future<void> setVolumeSliderOpacity(double opacity) async {
    _volumeSliderOpacity = opacity;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyVolumeSliderOpacity, opacity);
  }

  Future<void> setVolumeSliderMode(String mode) async {
    _volumeSliderMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyVolumeSliderMode, mode);
  }

  Future<void> setVolumeSliderAutoDelay(int seconds) async {
    _volumeSliderAutoDelay = seconds;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyVolumeSliderAutoDelay, seconds);
  }

  Future<void> setVolumeControlMode(String mode) async {
    final String validated = (mode == 'POSITION') ? 'POSITION' : 'SLIDER';
    _volumeControlMode = validated;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyVolumeControlMode, validated);
  }

  Future<void> setMenuControlMode(String mode) async {
    final String validated = (mode == 'BRIGHTNESS') ? 'BRIGHTNESS' : 'NORMAL';
    _menuControlMode = validated;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMenuControlMode, validated);
  }

  /// Updates the in-memory boost and sends it to native without notifying listeners or writing prefs.
  Future<void> setVolumeBoostLive(int percent) async {
    _volumeBoost = percent;
    try {
      const channel = MethodChannel('com.sonoou.movies/adblock');
      await channel.invokeMethod('setVolumeBoost', {'boostPercent': percent});
    } catch (_) {}
  }

  /// Persists the committed volume boost to SharedPreferences and notifies listeners once.
  Future<void> commitVolumeBoost(int percent) async {
    _volumeBoost = percent;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyVolumeBoost, percent);
  }

  Future<void> setVolumeBoost(int percent) async {
    _volumeBoost = percent;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyVolumeBoost, percent);

    try {
      final channel = MethodChannel('com.sonoou.movies/adblock');
      await channel.invokeMethod('setVolumeBoost', {'boostPercent': percent});
    } catch (_) {}
  }

  Future<void> toggleJavaScript(bool enabled) async {
    _javaScriptEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyJsEnabled, enabled);
  }

  Future<void> toggleAdBlocker(bool enabled) async {
    _adBlockerEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAdBlockEnabled, enabled);
  }

  Future<void> toggleDesktopMode(bool enabled) async {
    _desktopMode = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDesktopMode, enabled);
  }

  Future<void> setSecureDnsEnabled(bool enabled) async {
    if (enabled && !_secureDnsSupported) {
      return;
    }
    _secureDnsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySecureDnsEnabled, enabled);

    if (!enabled) {
      final int seq = ++_secureDnsRequestSeq;
      _secureDnsActive = false;
      _secureDnsError = null;
      notifyListeners();
      await NativeAdblockBridge.disableSecureDns();
      if (seq != _secureDnsRequestSeq) return;
      _secureDnsRevision++;
      notifyListeners();
      return;
    }

    await _applySecureDnsInternal(isUpdate: true, bumpRevision: true);
    notifyListeners();
  }

  Future<void> setSecureDnsProvider(String provider) async {
    final String validated = (provider == 'CLOUDFLARE' ||
            provider == 'GOOGLE' ||
            provider == 'ADGUARD' ||
            provider == 'CUSTOM')
        ? provider
        : 'CLOUDFLARE';
    _secureDnsProvider = validated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySecureDnsProvider, validated);

    if (_secureDnsEnabled && _secureDnsSupported) {
      await _applySecureDnsInternal(isUpdate: true, bumpRevision: true);
    }
    notifyListeners();
  }

  Future<bool> setSecureDnsCustomUrl(String rawUrl) async {
    final String trimmed = rawUrl.trim();
    if (!isValidDohUrl(trimmed)) {
      return false;
    }
    _secureDnsCustomUrl = trimmed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySecureDnsCustomUrl, trimmed);

    if (_secureDnsEnabled &&
        _secureDnsSupported &&
        _secureDnsProvider == 'CUSTOM') {
      await _applySecureDnsInternal(isUpdate: true, bumpRevision: true);
    }
    notifyListeners();
    return true;
  }

  Future<void> setSecureDnsMode(String mode) async {
    final String validated = (mode == 'STRICT') ? 'STRICT' : 'AUTO';
    _secureDnsMode = validated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySecureDnsMode, validated);

    if (_secureDnsEnabled && _secureDnsSupported) {
      await _applySecureDnsInternal(isUpdate: true, bumpRevision: true);
    }
    notifyListeners();
  }

  Future<void> retrySecureDns() async {
    if (!_secureDnsEnabled) return;
    _secureDnsSupported = (!kIsWeb && Platform.isAndroid)
        ? await NativeAdblockBridge.isSecureDnsSupported()
        : false;
    if (_secureDnsSupported) {
      await _applySecureDnsInternal(isUpdate: true, bumpRevision: true);
    } else {
      _secureDnsActive = false;
      _secureDnsError = null;
    }
    notifyListeners();
  }

  Future<void> _applySecureDnsInternal({
    required bool isUpdate,
    required bool bumpRevision,
  }) async {
    final int seq = ++_secureDnsRequestSeq;
    final String targetUrl = effectiveSecureDnsUrl;
    final bool isStrict = _secureDnsMode == 'STRICT';

    if (!isValidDohUrl(targetUrl)) {
      await NativeAdblockBridge.disableSecureDns();
      if (seq != _secureDnsRequestSeq) return;
      _secureDnsActive = false;
      _secureDnsError = isStrict
          ? 'Enter a valid https:// DNS URL in Settings.'
          : 'Custom DNS URL is empty or invalid. Browsing with system DNS.';
      if (bumpRevision) {
        _secureDnsRevision++;
      }
      return;
    }

    final Map<String, dynamic> response = isUpdate
        ? await NativeAdblockBridge.updateSecureDns(
            url: targetUrl,
            strict: isStrict,
          )
        : await NativeAdblockBridge.enableSecureDns(
            url: targetUrl,
            strict: isStrict,
          );
    if (seq != _secureDnsRequestSeq) return;

    final bool supported = (response['supported'] as bool?) ?? true;
    final bool ok = (response['ok'] as bool?) ?? false;
    _secureDnsSupported = supported;

    if (!supported) {
      _secureDnsActive = false;
      _secureDnsError = null;
      return;
    }

    if (ok) {
      _secureDnsActive = true;
      _secureDnsError = null;
    } else {
      _secureDnsActive = false;
      _secureDnsError = isStrict
          ? 'Secure DNS proxy could not start. Pages are blocked in Strict mode.'
          : 'Secure DNS proxy could not start. Browsing normally with system DNS.';
    }

    if (bumpRevision) {
      _secureDnsRevision++;
    }
  }

  bool isAdAllowedForSite(String domain) {
    return _perSiteAdAllowedMap[domain] ?? false;
  }

  Future<void> toggleAllowAdsForSite(String domain, bool allow) async {
    _perSiteAdAllowedMap[domain] = allow;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_keyPerSiteAdAllowed$domain', allow);
  }

  Future<void> setHomepageUrl(String url) async {
    _homepageUrl = url;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyHomepage, url);
  }

  Future<void> addAllowedDomain(String domain) async {
    String cleanDomain = domain.trim().toLowerCase();
    if (!_allowedDomains.contains(cleanDomain)) {
      _allowedDomains.add(cleanDomain);
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_keyAllowedDomains, _allowedDomains);
      await NativeAdblockBridge.updateWhitelist(_allowedDomains);
    }
  }

  Future<void> removeAllowedDomain(String domain) async {
    _allowedDomains.remove(domain);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyAllowedDomains, _allowedDomains);
    await NativeAdblockBridge.updateWhitelist(_allowedDomains);
  }

  Future<void> resetAllowedDomains() async {
    _allowedDomains = List.from(BrowserConfig.defaultAllowlist);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyAllowedDomains, _allowedDomains);
    await NativeAdblockBridge.updateWhitelist(_allowedDomains);
  }

  void incrementAdCount() {
    _blockedStats['ads'] = (_blockedStats['ads'] ?? 0) + 1;
    notifyListeners();
  }

  void resetAdCount() async {
    _blockedStats = {'ads': 0, 'trackers': 0, 'popups': 0, 'redirects': 0, 'externalIntents': 0};
    await NativeAdblockBridge.resetStats();
    notifyListeners();
  }

  void startKillTimer(int minutes) {
    if (minutes <= 0) {
      resetKillTimer();
      return;
    }
    _killAppTimer?.cancel();
    _selectedKillAppMinutes = minutes;
    _killAppTotalSeconds = minutes * 60;
    _killAppRemainingSeconds = minutes * 60;
    notifyListeners();

    _killAppTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_killAppRemainingSeconds > 1) {
        _killAppRemainingSeconds--;
        notifyListeners();
      } else {
        _executeAppKill();
      }
    });
  }

  void resetKillTimer() {
    _killAppTimer?.cancel();
    _killAppTimer = null;
    _selectedKillAppMinutes = null;
    _killAppTotalSeconds = 0;
    _killAppRemainingSeconds = 0;
    notifyListeners();
  }

  void _executeAppKill() {
    _killAppTimer?.cancel();
    _killAppTimer = null;
    _selectedKillAppMinutes = null;
    _killAppTotalSeconds = 0;
    _killAppRemainingSeconds = 0;
    notifyListeners();

    try {
      SystemNavigator.pop(animated: true);
    } catch (_) {}
    try {
      exit(0);
    } catch (_) {}
  }
}
