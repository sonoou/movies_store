import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:provider/provider.dart';

import '../models/browser_config.dart';
import '../models/browser_settings.dart';
import '../services/native_adblock_bridge.dart';
import '../services/allowlist_service.dart';
import '../services/update_service.dart';
import '../theme/app_colors.dart';
import '../utils/url_utils.dart';
import '../widgets/custom_toolbar.dart';
import '../widgets/bottom_status_bar.dart';
import 'settings_screen.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> with WidgetsBindingObserver {
  static const String _keyFabX = 'fab_position_x';
  static const String _keyFabY = 'fab_position_y';
  static const String _keyMenuFabT = 'menu_fab_t';
  static const String _keyMenuFabXFrac = 'menu_fab_x_frac';
  static const String _keyVolFabT = 'vol_fab_t';
  static const String _keyVolFabXFrac = 'vol_fab_x_frac';
  static const String _keyVolFabSliderXFrac = 'vol_fab_slider_x_frac';
  static const String _keyVolFabSliderYFrac = 'vol_fab_slider_y_frac';
  static const String _keyTimerFabX = 'timer_fab_position_x';
  static const String _keyTimerFabY = 'timer_fab_position_y';

  late final WebViewController _webViewController;

  String _currentUrl = BrowserConfig.defaultHomepage;
  String _pageTitle = 'Secure Browser';
  int _loadingProgress = 0;
  bool _isLoading = false;
  bool _isOffline = false;
  bool _hasLoadedInitialUrl = false;
  int _lastSecureDnsRevision = 0;
  String? _lastShownSecureDnsNotice;
  static const String _desktopUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';
  static const String _mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36';
  bool _lastDesktopMode = false;
  Color? _lastWebViewBgColor;

  // Bars hidden by default on app open as requested
  bool _isBarsVisible = false;
  Timer? _autoHideTimer;

  // ValueNotifier for zero-lag smooth 120Hz Draggable Floating Menu Button
  final ValueNotifier<Offset?> _fabPosNotifier = ValueNotifier<Offset?>(null);
  Offset? _savedNormalMenuPos;
  double _menuT = 0.0;
  double? _menuXFrac;
  bool _menuFabLoaded = false;
  String? _lastMenuControlMode;
  int _menuModeSwitchSeq = 0;
  DateTime? _lastBrightnessSentAt;
  double? _lastSentBrightness;
  Offset _startFabOffset = Offset.zero;
  Offset _startFocalPoint = Offset.zero;
  bool _isDraggingFab = false;

  // ValueNotifier for zero-lag smooth 120Hz Draggable Floating Volume Button
  final ValueNotifier<Offset?> _volPosNotifier = ValueNotifier<Offset?>(null);
  final ValueNotifier<int> _appliedVolPercentNotifier = ValueNotifier<int>(100);
  final ValueNotifier<double> _sliderTargetNotifier = ValueNotifier<double>(100.0);
  double _volT = 0.0;
  double? _volXFrac;
  double? _sliderXFrac;
  double? _sliderYFrac;
  String? _lastVolumeControlMode;
  int _targetVolPercent = 100;
  Timer? _volRampTimer;
  bool _showVolumeSlider = false;
  Timer? _volumeSliderTimer;
  Offset _startVolOffset = Offset.zero;
  Offset _startVolFocalPoint = Offset.zero;
  bool _isDraggingVolFab = false;

  // ValueNotifier for zero-lag smooth 120Hz Draggable Floating Sleep/Kill Timer Button
  final ValueNotifier<Offset?> _timerFabPosNotifier = ValueNotifier<Offset?>(null);
  Offset _startTimerOffset = Offset.zero;
  Offset _startTimerFocalPoint = Offset.zero;
  bool _isDraggingTimerFab = false;

  // App's Internal Manual Floating Rotation Button State
  static const int _rot0 = 0;
  static const int _rot90 = 1;
  static const int _rot180 = 2;
  static const int _rot270 = 3;
  int _displayRotation = _rot0;
  Offset? _lastResolvedRotPos;
  bool _showInternalRotationButton = false;
  DeviceOrientation _pendingTargetOrientationEnum = DeviceOrientation.portraitUp;
  Timer? _internalRotationTimer;
  static const MethodChannel _adblockChannel = MethodChannel('com.sonoou.movies/adblock');

  late StreamSubscription<List<ConnectivityResult>> _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initConnectivity();
    _initWebViewController();
    _loadFabPosition();
    _loadVolFabPosition();
    _loadTimerFabPosition();
    _initNativeMethodHandler();

    // Start with system bars hidden on app launch (Immersive Sticky Mode)
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    NativeAdblockBridge.enableImmersiveMode();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      UpdateService.checkForUpdate(context);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final Color bg = context.colors.background;
    if (_lastWebViewBgColor != bg) {
      _lastWebViewBgColor = bg;
      _webViewController.setBackgroundColor(bg);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final settings = Provider.of<BrowserSettings>(context, listen: false);
      if (settings.isInitialized && settings.menuControlMode == 'BRIGHTNESS') {
        _sendBrightnessIfNeeded(_brightnessFromT(_menuT), force: true);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _internalRotationTimer?.cancel();
    _volRampTimer?.cancel();
    _volumeSliderTimer?.cancel();
    _fabPosNotifier.dispose();
    _volPosNotifier.dispose();
    _appliedVolPercentNotifier.dispose();
    _sliderTargetNotifier.dispose();
    _timerFabPosNotifier.dispose();
    _autoHideTimer?.cancel();
    _connectivitySubscription.cancel();
    super.dispose();
  }

  double _tFromY(double y, Size screenSize, double btnSize) {
    const double minY = 4.0;
    final double maxY = math.max(minY, screenSize.height - btnSize - 4.0);
    final double range = maxY - minY;
    if (range <= 0) return 0.0;
    return ((maxY - y) / range).clamp(0.0, 1.0);
  }

  int _volPercentFromT(double t) => 100 + (300 * t.clamp(0.0, 1.0)).round();

  double _brightnessFromT(double t) =>
      (0.05 + 0.95 * t.clamp(0.0, 1.0)).clamp(0.05, 1.0);

  double _tFromBrightness(double level) =>
      ((level - 0.05) / 0.95).clamp(0.0, 1.0);

  void _sendBrightnessIfNeeded(double level, {bool force = false}) {
    final double clamped = level.clamp(0.05, 1.0);
    final DateTime now = DateTime.now();
    if (!force) {
      if (_lastBrightnessSentAt != null &&
          now.difference(_lastBrightnessSentAt!).inMilliseconds < 30) {
        return;
      }
      if (_lastSentBrightness != null &&
          (clamped - _lastSentBrightness!).abs() + 1e-6 < 0.01) {
        return;
      }
    }
    _lastBrightnessSentAt = now;
    _lastSentBrightness = clamped;
    NativeAdblockBridge.setScreenBrightness(clamped);
  }

  Offset _offsetFromFractions(
    double t,
    double? xFrac,
    Size screenSize,
    double btnSize, {
    required double defaultX,
  }) {
    const double minY = 4.0;
    final double maxY = math.max(minY, screenSize.height - btnSize - 4.0);
    final double y = maxY - t.clamp(0.0, 1.0) * (maxY - minY);
    final double rawX = xFrac != null ? xFrac * screenSize.width : defaultX;
    return _clampToScreen(Offset(rawX, y), screenSize, btnSize);
  }

  Offset _sliderOffsetFromFractions(double? xFrac, double? yFrac, Size screenSize, double btnSize) {
    final double rawX = xFrac != null ? xFrac * screenSize.width : 8.0;
    final double rawY = yFrac != null
        ? yFrac * screenSize.height
        : screenSize.height - btnSize - 90.0;
    return _clampToScreen(Offset(rawX, rawY), screenSize, btnSize);
  }

  void _startVolumeSliderTimer() {
    _volumeSliderTimer?.cancel();
    final settings = Provider.of<BrowserSettings>(context, listen: false);
    if (settings.volumeSliderMode == 'AUTO') {
      _volumeSliderTimer = Timer(Duration(seconds: settings.volumeSliderAutoDelay), () {
        if (mounted && _showVolumeSlider) {
          setState(() {
            _showVolumeSlider = false;
          });
        }
      });
    }
  }

  void _setTargetVolPercent(int target) {
    final int clamped = target.clamp(100, 400);
    _targetVolPercent = clamped;
    _sliderTargetNotifier.value = clamped.toDouble();
    final int current = _appliedVolPercentNotifier.value;

    if (clamped == current) {
      _volRampTimer?.cancel();
      _volRampTimer = null;
      return;
    }

    if (clamped < current) {
      _volRampTimer?.cancel();
      _volRampTimer = null;
      _applyVolPercent(clamped);
      return;
    }

    // Ramp up by at most 10 percentage points every 50 ms
    if (_volRampTimer == null || !_volRampTimer!.isActive) {
      _volRampTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
        if (!mounted) {
          timer.cancel();
          _volRampTimer = null;
          return;
        }
        final int applied = _appliedVolPercentNotifier.value;
        if (_targetVolPercent <= applied) {
          timer.cancel();
          _volRampTimer = null;
          if (_targetVolPercent < applied) {
            _applyVolPercent(_targetVolPercent);
          }
          return;
        }
        final int next = math.min(_targetVolPercent, applied + 10);
        _applyVolPercent(next);
        if (next >= _targetVolPercent) {
          timer.cancel();
          _volRampTimer = null;
        }
      });
    }
  }

  void _applyVolPercent(int percent) {
    if (_appliedVolPercentNotifier.value == percent) return;
    _appliedVolPercentNotifier.value = percent;
    if (!mounted) return;
    Provider.of<BrowserSettings>(context, listen: false).setVolumeBoostLive(percent);
  }

  bool _buttonsOverlap(Offset posA, double sizeA, Offset posB, double sizeB) {
    final double minDistance = (sizeA + sizeB) / 2.0 + 8.0;
    final double dx = (posA.dx + sizeA / 2.0) - (posB.dx + sizeB / 2.0);
    final double dy = (posA.dy + sizeA / 2.0) - (posB.dy + sizeB / 2.0);
    return math.sqrt(dx * dx + dy * dy) < minDistance;
  }

  Offset _rotationButtonPos(int rotation, Size screenSize, double btnSize) {
    final Offset rawPos;
    switch (rotation) {
      case _rot90:
        rawPos = Offset(screenSize.width - btnSize - 90.0, 20.0);
        break;
      case _rot180:
        rawPos = const Offset(20.0, 90.0);
        break;
      case _rot270:
        rawPos = Offset(90.0, screenSize.height - btnSize - 20.0);
        break;
      case _rot0:
      default:
        rawPos = Offset(
          screenSize.width - btnSize - 20.0,
          screenSize.height - btnSize - 90.0,
        );
        break;
    }
    return _clampToScreen(rawPos, screenSize, btnSize);
  }

  Map<String, dynamic> _rotationObstacle(BrowserSettings settings, Size screenSize) {
    final Offset rotPos = _rotationButtonPos(
      _displayRotation,
      screenSize,
      settings.rotationBtnSize,
    );
    return {'pos': rotPos, 'size': settings.rotationBtnSize};
  }

  Offset _currentMenuPos(BrowserSettings settings, Size screenSize) {
    final double menuSize = settings.fabSize;
    if (settings.menuControlMode == 'BRIGHTNESS') {
      return _offsetFromFractions(
        _menuT,
        _menuXFrac,
        screenSize,
        menuSize,
        defaultX: screenSize.width - menuSize - 8.0,
      );
    }
    final Offset defaultMenuPos = Offset(
      screenSize.width - menuSize - 8.0,
      screenSize.height - menuSize - 90.0,
    );
    return _clampToScreen(_fabPosNotifier.value ?? defaultMenuPos, screenSize, menuSize);
  }

  Offset _currentVolPos(BrowserSettings settings, Size screenSize) {
    final double volSize = settings.volumeBtnSize;
    if (settings.volumeControlMode == 'POSITION') {
      return _offsetFromFractions(
        _volT,
        _volXFrac,
        screenSize,
        volSize,
        defaultX: 8.0,
      );
    }
    return _clampToScreen(
      _volPosNotifier.value ??
          _sliderOffsetFromFractions(_sliderXFrac, _sliderYFrac, screenSize, volSize),
      screenSize,
      volSize,
    );
  }

  void _resolveButtonsAgainstRotation(BrowserSettings settings, Size screenSize) {
    final Map<String, dynamic> rotObs = _rotationObstacle(settings, screenSize);
    final Offset rotPos = rotObs['pos'] as Offset;
    final double rotSize = rotObs['size'] as double;

    final double menuSize = settings.fabSize;
    final double volSize = settings.volumeBtnSize;
    final double timerSize = settings.fabSize.clamp(44.0, 58.0);
    final bool menuPosBound = settings.menuControlMode == 'BRIGHTNESS';
    final bool volPosBound = settings.volumeControlMode == 'POSITION';

    Offset menuPos = _currentMenuPos(settings, screenSize);
    Offset volPos = _currentVolPos(settings, screenSize);
    Offset? timerPos = settings.isKillTimerActive
        ? _clampToScreen(
            _timerFabPosNotifier.value ?? const Offset(12.0, 64.0),
            screenSize,
            timerSize,
          )
        : null;
    bool moved = false;

    if (menuPosBound && _buttonsOverlap(menuPos, menuSize, rotPos, rotSize)) {
      final double resolvedX = _resolveHorizontalFreeX(
        currentX: menuPos.dx,
        fixedY: menuPos.dy,
        btnSize: menuSize,
        obstacles: [
          rotObs,
          {'pos': volPos, 'size': volSize},
          if (timerPos != null) {'pos': timerPos, 'size': timerSize},
        ],
        screenSize: screenSize,
      );
      if ((resolvedX - menuPos.dx).abs() > 0.01) {
        final double xFrac = screenSize.width > 0
            ? (resolvedX / screenSize.width).clamp(0.0, 1.0)
            : 0.0;
        _menuXFrac = xFrac;
        menuPos = Offset(resolvedX, menuPos.dy);
        _fabPosNotifier.value = menuPos;
        _saveMenuFabXFrac(xFrac);
        moved = true;
      }
    }

    if (volPosBound && _buttonsOverlap(volPos, volSize, rotPos, rotSize)) {
      final double resolvedX = _resolveHorizontalFreeX(
        currentX: volPos.dx,
        fixedY: volPos.dy,
        btnSize: volSize,
        obstacles: [
          rotObs,
          {'pos': menuPos, 'size': menuSize},
          if (timerPos != null) {'pos': timerPos, 'size': timerSize},
        ],
        screenSize: screenSize,
      );
      if ((resolvedX - volPos.dx).abs() > 0.01) {
        final double xFrac = screenSize.width > 0
            ? (resolvedX / screenSize.width).clamp(0.0, 1.0)
            : 0.0;
        _volXFrac = xFrac;
        volPos = Offset(resolvedX, volPos.dy);
        _volPosNotifier.value = volPos;
        _saveVolFabXFrac(xFrac);
        moved = true;
      }
    }

    if (!menuPosBound && _buttonsOverlap(menuPos, menuSize, rotPos, rotSize)) {
      menuPos = _resolveMultiCollision(
        candidatePos: menuPos,
        candidateSize: menuSize,
        obstacles: [
          rotObs,
          {'pos': volPos, 'size': volSize},
          if (timerPos != null) {'pos': timerPos, 'size': timerSize},
        ],
        screenSize: screenSize,
      );
      _fabPosNotifier.value = menuPos;
      _saveFabPosition(menuPos.dx, menuPos.dy);
      moved = true;
    }

    if (!volPosBound && _buttonsOverlap(volPos, volSize, rotPos, rotSize)) {
      volPos = _resolveMultiCollision(
        candidatePos: volPos,
        candidateSize: volSize,
        obstacles: [
          rotObs,
          {'pos': menuPos, 'size': menuSize},
          if (timerPos != null) {'pos': timerPos, 'size': timerSize},
        ],
        screenSize: screenSize,
      );
      final double xFrac = screenSize.width > 0
          ? (volPos.dx / screenSize.width).clamp(0.0, 1.0)
          : 0.0;
      final double yFrac = screenSize.height > 0
          ? (volPos.dy / screenSize.height).clamp(0.0, 1.0)
          : 0.0;
      _sliderXFrac = xFrac;
      _sliderYFrac = yFrac;
      _volPosNotifier.value = volPos;
      _saveVolFabSliderPosition(xFrac, yFrac);
      moved = true;
    }

    if (timerPos != null && _buttonsOverlap(timerPos, timerSize, rotPos, rotSize)) {
      final Offset resolvedTimer = _resolveMultiCollision(
        candidatePos: timerPos,
        candidateSize: timerSize,
        obstacles: [
          rotObs,
          {'pos': menuPos, 'size': menuSize},
          {'pos': volPos, 'size': volSize},
        ],
        screenSize: screenSize,
      );
      _timerFabPosNotifier.value = resolvedTimer;
      _saveTimerFabPosition(resolvedTimer.dx, resolvedTimer.dy);
      moved = true;
    }

    if (moved && mounted) {
      setState(() {});
    }
  }

  double _resolveHorizontalFreeX({
    required double currentX,
    required double fixedY,
    required double btnSize,
    required List<Map<String, dynamic>> obstacles,
    required Size screenSize,
  }) {
    const double minX = 4.0;
    final double maxX = math.max(minX, screenSize.width - btnSize - 4.0);
    final double clampedX = currentX.clamp(minX, maxX);

    bool overlapsAny(double candX) {
      final Offset candPos = Offset(candX, fixedY);
      for (final obstacle in obstacles) {
        if (_buttonsOverlap(
          candPos,
          btnSize,
          obstacle['pos'] as Offset,
          obstacle['size'] as double,
        )) {
          return true;
        }
      }
      return false;
    }

    if (!overlapsAny(clampedX)) return clampedX;

    final List<double> candidates = <double>[minX, maxX];
    final double candCenterY = fixedY + btnSize / 2.0;

    for (final obstacle in obstacles) {
      final Offset obsPos = obstacle['pos'] as Offset;
      final double obsSize = obstacle['size'] as double;
      final double minDistance = (btnSize + obsSize) / 2.0 + 8.0;
      final double obsCenterX = obsPos.dx + obsSize / 2.0;
      final double obsCenterY = obsPos.dy + obsSize / 2.0;
      final double dy = candCenterY - obsCenterY;

      if (dy.abs() < minDistance) {
        final double dxNeeded = math.sqrt(minDistance * minDistance - dy * dy);
        final double leftX = obsCenterX - dxNeeded - btnSize / 2.0 - 0.05;
        final double rightX = obsCenterX + dxNeeded - btnSize / 2.0 + 0.05;
        if (leftX >= minX && leftX <= maxX) candidates.add(leftX);
        if (rightX >= minX && rightX <= maxX) candidates.add(rightX);
      }
    }

    double? bestX;
    double bestDist = double.infinity;
    for (final double candX in candidates) {
      if (!overlapsAny(candX)) {
        final double dist = (candX - clampedX).abs();
        if (dist < bestDist) {
          bestDist = dist;
          bestX = candX;
        }
      }
    }

    return bestX ?? clampedX;
  }

  void _resolveCollisionsAfterPositionDrag({
    required BrowserSettings settings,
    required Size screenSize,
    required bool draggedIsMenu,
    required Offset anchorPos,
    required double anchorSize,
  }) {
    final List<Map<String, dynamic>> baseObstacles = [
      {'pos': anchorPos, 'size': anchorSize},
      if (_showInternalRotationButton) _rotationObstacle(settings, screenSize),
    ];

    late Offset partnerPos;
    late double partnerSize;
    bool partnerMoved = false;

    if (draggedIsMenu) {
      partnerSize = settings.volumeBtnSize;
      if (settings.volumeControlMode == 'POSITION') {
        partnerPos = _offsetFromFractions(
          _volT,
          _volXFrac,
          screenSize,
          partnerSize,
          defaultX: 8.0,
        );
        if (_buttonsOverlap(partnerPos, partnerSize, anchorPos, anchorSize)) {
          final double resolvedX = _resolveHorizontalFreeX(
            currentX: partnerPos.dx,
            fixedY: partnerPos.dy,
            btnSize: partnerSize,
            obstacles: baseObstacles,
            screenSize: screenSize,
          );
          if ((resolvedX - partnerPos.dx).abs() > 0.01) {
            final double xFrac = screenSize.width > 0
                ? (resolvedX / screenSize.width).clamp(0.0, 1.0)
                : 0.0;
            _volXFrac = xFrac;
            partnerPos = Offset(resolvedX, partnerPos.dy);
            _volPosNotifier.value = partnerPos;
            _saveVolFabXFrac(xFrac);
            partnerMoved = true;
          }
        }
      } else {
        partnerPos = _clampToScreen(
          _volPosNotifier.value ??
              _sliderOffsetFromFractions(_sliderXFrac, _sliderYFrac, screenSize, partnerSize),
          screenSize,
          partnerSize,
        );
        if (_buttonsOverlap(partnerPos, partnerSize, anchorPos, anchorSize)) {
          partnerPos = _resolveMultiCollision(
            candidatePos: partnerPos,
            candidateSize: partnerSize,
            obstacles: baseObstacles,
            screenSize: screenSize,
          );
          final double xFrac = screenSize.width > 0
              ? (partnerPos.dx / screenSize.width).clamp(0.0, 1.0)
              : 0.0;
          final double yFrac = screenSize.height > 0
              ? (partnerPos.dy / screenSize.height).clamp(0.0, 1.0)
              : 0.0;
          _sliderXFrac = xFrac;
          _sliderYFrac = yFrac;
          _volPosNotifier.value = partnerPos;
          _saveVolFabSliderPosition(xFrac, yFrac);
          partnerMoved = true;
        }
      }
    } else {
      partnerSize = settings.fabSize;
      if (settings.menuControlMode == 'BRIGHTNESS') {
        partnerPos = _offsetFromFractions(
          _menuT,
          _menuXFrac,
          screenSize,
          partnerSize,
          defaultX: screenSize.width - partnerSize - 8.0,
        );
        if (_buttonsOverlap(partnerPos, partnerSize, anchorPos, anchorSize)) {
          final double resolvedX = _resolveHorizontalFreeX(
            currentX: partnerPos.dx,
            fixedY: partnerPos.dy,
            btnSize: partnerSize,
            obstacles: baseObstacles,
            screenSize: screenSize,
          );
          if ((resolvedX - partnerPos.dx).abs() > 0.01) {
            final double xFrac = screenSize.width > 0
                ? (resolvedX / screenSize.width).clamp(0.0, 1.0)
                : 0.0;
            _menuXFrac = xFrac;
            partnerPos = Offset(resolvedX, partnerPos.dy);
            _fabPosNotifier.value = partnerPos;
            _saveMenuFabXFrac(xFrac);
            partnerMoved = true;
          }
        }
      } else {
        final Offset defaultMenuPos = Offset(
          screenSize.width - partnerSize - 8.0,
          screenSize.height - partnerSize - 90.0,
        );
        partnerPos = _clampToScreen(
          _fabPosNotifier.value ?? defaultMenuPos,
          screenSize,
          partnerSize,
        );
        if (_buttonsOverlap(partnerPos, partnerSize, anchorPos, anchorSize)) {
          partnerPos = _resolveMultiCollision(
            candidatePos: partnerPos,
            candidateSize: partnerSize,
            obstacles: baseObstacles,
            screenSize: screenSize,
          );
          _fabPosNotifier.value = partnerPos;
          _saveFabPosition(partnerPos.dx, partnerPos.dy);
          partnerMoved = true;
        }
      }
    }

    if (settings.isKillTimerActive) {
      final double timerSize = settings.fabSize.clamp(44.0, 58.0);
      const Offset defaultTimerPos = Offset(12.0, 64.0);
      final Offset timerPos = _clampToScreen(
        _timerFabPosNotifier.value ?? defaultTimerPos,
        screenSize,
        timerSize,
      );

      final bool hitsAnchor =
          _buttonsOverlap(timerPos, timerSize, anchorPos, anchorSize);
      final bool hitsPartner =
          partnerMoved && _buttonsOverlap(timerPos, timerSize, partnerPos, partnerSize);

      if (hitsAnchor || hitsPartner) {
        final List<Map<String, dynamic>> timerObstacles = [
          ...baseObstacles,
          {'pos': partnerPos, 'size': partnerSize},
        ];
        final Offset resolvedTimer = _resolveMultiCollision(
          candidatePos: timerPos,
          candidateSize: timerSize,
          obstacles: timerObstacles,
          screenSize: screenSize,
        );
        _timerFabPosNotifier.value = resolvedTimer;
        _saveTimerFabPosition(resolvedTimer.dx, resolvedTimer.dy);
      }
    }
  }

  DeviceOrientation _mapStringToOrientation(String target) {
    switch (target) {
      case 'LANDSCAPE_RIGHT':
        return DeviceOrientation.landscapeRight;
      case 'PORTRAIT_DOWN':
        return DeviceOrientation.portraitDown;
      case 'LANDSCAPE_LEFT':
        return DeviceOrientation.landscapeLeft;
      case 'PORTRAIT_UP':
      default:
        return DeviceOrientation.portraitUp;
    }
  }

  void _applyDisplayRotation(int? rotation) {
    if (rotation != null && rotation != _displayRotation && mounted) {
      setState(() {
        _displayRotation = rotation;
      });
    }
  }

  Future<void> _fetchInitialDisplayRotation() async {
    try {
      final int? rotation = await _adblockChannel.invokeMethod<int>('getDisplayRotation');
      _applyDisplayRotation(rotation);
    } catch (_) {}
  }

  void _initNativeMethodHandler() {
    _adblockChannel.setMethodCallHandler((call) async {
      if (call.method == 'onDisplayRotation') {
        final dynamic args = call.arguments;
        final int? rotation = args is Map ? args['rotation'] as int? : null;
        _applyDisplayRotation(rotation);
      } else if (call.method == 'onPhysicalTilt') {
        final String? target = call.arguments['targetOrientation'];
        if (target != null && mounted) {
          final settings = Provider.of<BrowserSettings>(context, listen: false);
          final DeviceOrientation targetEnum = _mapStringToOrientation(target);

          if (settings.appAutoRotate) {
            // In-App Auto-Rotate is ON: Directly set exact physical orientation (4-way 360 degree supported!)
            SystemChrome.setPreferredOrientations([targetEnum]);
          } else {
            // In-App Auto-Rotate is OFF: Show internal 5s floating rotation button
            _internalRotationTimer?.cancel();
            setState(() {
              _pendingTargetOrientationEnum = targetEnum;
              _showInternalRotationButton = true;
            });

            _internalRotationTimer = Timer(const Duration(seconds: 5), () {
              if (mounted) {
                setState(() {
                  _showInternalRotationButton = false;
                });
              }
            });
          }
        }
      }
    });
    _fetchInitialDisplayRotation();
  }

  Future<void> _loadFabPosition() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final double? savedX = prefs.getDouble(_keyFabX);
      final double? savedY = prefs.getDouble(_keyFabY);
      final double? savedMenuT = prefs.getDouble(_keyMenuFabT);
      final double? savedMenuXFrac = prefs.getDouble(_keyMenuFabXFrac);
      final String? savedMode = prefs.getString('menu_control_mode');
      final String effectiveMode =
          (savedMode == 'BRIGHTNESS') ? 'BRIGHTNESS' : 'NORMAL';
      if (!mounted) return;

      final Offset? normalPos =
          (savedX != null && savedY != null) ? Offset(savedX, savedY) : null;

      double initialMenuT = savedMenuT != null ? savedMenuT.clamp(0.0, 1.0) : 0.0;
      if (effectiveMode == 'BRIGHTNESS') {
        if (savedMenuT != null) {
          _sendBrightnessIfNeeded(_brightnessFromT(initialMenuT), force: true);
        } else {
          final double sysBrightness =
              await NativeAdblockBridge.getSystemBrightness();
          if (!mounted) return;
          initialMenuT = _tFromBrightness(sysBrightness);
          _sendBrightnessIfNeeded(_brightnessFromT(initialMenuT), force: true);
        }
      }

      if (!mounted) return;
      setState(() {
        _savedNormalMenuPos = normalPos;
        _menuT = initialMenuT;
        _menuXFrac = savedMenuXFrac?.clamp(0.0, 1.0);
        if (effectiveMode == 'NORMAL' && normalPos != null) {
          _fabPosNotifier.value = normalPos;
        }
        _lastMenuControlMode ??= effectiveMode;
        _menuFabLoaded = true;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _menuFabLoaded = true;
        });
      }
    }
  }

  Future<void> _saveFabPosition(double x, double y) async {
    _savedNormalMenuPos = Offset(x, y);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyFabX, x);
      await prefs.setDouble(_keyFabY, y);
    } catch (_) {}
  }

  Future<void> _saveMenuFabBrightnessPosition(double t, double xFrac) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyMenuFabT, t.clamp(0.0, 1.0));
      await prefs.setDouble(_keyMenuFabXFrac, xFrac.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> _saveMenuFabBrightnessT(double t) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyMenuFabT, t.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> _saveMenuFabXFrac(double xFrac) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyMenuFabXFrac, xFrac.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> _handleRuntimeMenuModeSwitch(String newMode) async {
    if (newMode == 'BRIGHTNESS') {
      final int seq = ++_menuModeSwitchSeq;
      final double sysBrightness =
          await NativeAdblockBridge.getSystemBrightness();
      if (!mounted ||
          seq != _menuModeSwitchSeq ||
          _lastMenuControlMode != 'BRIGHTNESS') {
        return;
      }
      final double derivedT = _tFromBrightness(sysBrightness);
      final double appliedLevel = _brightnessFromT(derivedT);
      await NativeAdblockBridge.setScreenBrightness(appliedLevel);
      if (!mounted ||
          seq != _menuModeSwitchSeq ||
          _lastMenuControlMode != 'BRIGHTNESS') {
        return;
      }
      _lastSentBrightness = appliedLevel;
      _lastBrightnessSentAt = DateTime.now();
      setState(() {
        _menuT = derivedT;
      });
      await _saveMenuFabBrightnessT(derivedT);
    } else {
      ++_menuModeSwitchSeq;
      await NativeAdblockBridge.setScreenBrightness(-1.0);
      _lastSentBrightness = null;
      _lastBrightnessSentAt = null;
      if (!mounted) return;
      setState(() {
        _fabPosNotifier.value = _savedNormalMenuPos;
      });
    }
  }

  Future<void> _loadVolFabPosition() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final double? savedT = prefs.getDouble(_keyVolFabT);
      final double? savedXFrac = prefs.getDouble(_keyVolFabXFrac);
      final double? savedSliderXFrac = prefs.getDouble(_keyVolFabSliderXFrac);
      final double? savedSliderYFrac = prefs.getDouble(_keyVolFabSliderYFrac);
      final String? savedMode = prefs.getString('volume_control_mode');
      final String effectiveMode =
          (savedMode == 'POSITION') ? 'POSITION' : 'SLIDER';
      final int savedBoost = (prefs.getInt('volume_boost') ?? 100).clamp(100, 400);
      if (!mounted) return;

      setState(() {
        _volT = savedT != null ? savedT.clamp(0.0, 1.0) : 0.0;
        _volXFrac = savedXFrac?.clamp(0.0, 1.0);
        _sliderXFrac = savedSliderXFrac?.clamp(0.0, 1.0);
        _sliderYFrac = savedSliderYFrac?.clamp(0.0, 1.0);
        _lastVolumeControlMode ??= effectiveMode;
      });

      final int initialTarget =
          effectiveMode == 'POSITION' ? _volPercentFromT(_volT) : savedBoost;
      _setTargetVolPercent(initialTarget);
    } catch (_) {}
  }

  Future<void> _saveVolFabPosition(double t, double xFrac) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyVolFabT, t.clamp(0.0, 1.0));
      await prefs.setDouble(_keyVolFabXFrac, xFrac.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> _saveVolFabXFrac(double xFrac) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyVolFabXFrac, xFrac.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> _saveVolFabSliderPosition(double xFrac, double yFrac) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyVolFabSliderXFrac, xFrac.clamp(0.0, 1.0));
      await prefs.setDouble(_keyVolFabSliderYFrac, yFrac.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> _loadTimerFabPosition() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      double? savedX = prefs.getDouble(_keyTimerFabX);
      double? savedY = prefs.getDouble(_keyTimerFabY);
      if (savedX != null && savedY != null && mounted) {
        _timerFabPosNotifier.value = Offset(savedX, savedY);
      }
    } catch (_) {}
  }

  Future<void> _saveTimerFabPosition(double x, double y) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_keyTimerFabX, x);
      await prefs.setDouble(_keyTimerFabY, y);
    } catch (_) {}
  }

  Offset _clampToScreen(Offset pos, Size screenSize, double btnSize) {
    final double minX = 4.0;
    final double minY = 4.0;
    final double maxX = math.max(minX, screenSize.width - btnSize - 4.0);
    final double maxY = math.max(minY, screenSize.height - btnSize - 4.0);

    return Offset(
      pos.dx.clamp(minX, maxX),
      pos.dy.clamp(minY, maxY),
    );
  }

  Offset _resolveMultiCollision({
    required Offset candidatePos,
    required double candidateSize,
    required List<Map<String, dynamic>> obstacles,
    required Size screenSize,
  }) {
    var pos = candidatePos;

    // 5-Pass Wall-Diverting Relaxation Solver: Guarantees 0% overlap even on physical screen edges
    for (int pass = 0; pass < 5; pass++) {
      pos = _clampToScreen(pos, screenSize, candidateSize);

      for (final obstacle in obstacles) {
        final Offset obsPos = obstacle['pos'] as Offset;
        final double obsSize = obstacle['size'] as double;

        final double minDistance = (candidateSize + obsSize) / 2.0 + 8.0; // 8px buffer spacing
        final Offset candCenter = Offset(pos.dx + candidateSize / 2.0, pos.dy + candidateSize / 2.0);
        final Offset obsCenter = Offset(obsPos.dx + obsSize / 2.0, obsPos.dy + obsSize / 2.0);

        double dx = candCenter.dx - obsCenter.dx;
        double dy = candCenter.dy - obsCenter.dy;
        double dist = math.sqrt(dx * dx + dy * dy);

        if (dist < minDistance) {
          if (dist == 0) {
            dx = 1.0;
            dy = 0.0;
            dist = 1.0;
          }

          final double overlap = minDistance - dist;
          double pushX = (dx / dist) * overlap;
          double pushY = (dy / dist) * overlap;

          double newX = pos.dx + pushX;
          double newY = pos.dy + pushY;

          // Edge Wall Force Redirection: If pushX hits left/right edge wall, divert push force along Y wall!
          if (newX <= 4.0 || newX >= screenSize.width - candidateSize - 4.0) {
            newY += (dy >= 0 ? 1.0 : -1.0) * overlap;
          }
          // If pushY hits top/bottom edge wall, divert push force along X wall!
          if (newY <= 4.0 || newY >= screenSize.height - candidateSize - 4.0) {
            newX += (dx >= 0 ? 1.0 : -1.0) * overlap;
          }

          pos = Offset(newX, newY);
          pos = _clampToScreen(pos, screenSize, candidateSize);
        }
      }
    }

    return pos;
  }

  void _initConnectivity() {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      bool offline = results.contains(ConnectivityResult.none);
      setState(() {
        _isOffline = offline;
      });
      if (!offline && _isOffline) {
        _reloadPage();
      }
    });
  }

  void _initWebViewController() {
    final settings = Provider.of<BrowserSettings>(context, listen: false);

    // Initial load uses persistent homepageUrl
    _currentUrl = settings.homepageUrl;
    _lastDesktopMode = settings.desktopMode;

    _webViewController = WebViewController()
      ..setJavaScriptMode(
        settings.javaScriptEnabled ? JavaScriptMode.unrestricted : JavaScriptMode.disabled,
      )
      ..setUserAgent(
        settings.desktopMode ? _desktopUserAgent : _mobileUserAgent,
      )
      ..addJavaScriptChannel(
        'FullscreenChannel',
        onMessageReceived: (JavaScriptMessage message) {
          if (message.message == 'ENTER') {
            SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
            NativeAdblockBridge.enableImmersiveMode();
            setState(() {
              _isBarsVisible = false;
            });
          } else if (message.message == 'EXIT') {
            SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
            NativeAdblockBridge.enableImmersiveMode();
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            if (mounted) {
              setState(() {
                _loadingProgress = progress;
                _isLoading = progress < 100;
              });
            }
          },
          onPageStarted: (String url) {
            if (mounted) {
              setState(() {
                _currentUrl = url;
                _isLoading = true;
              });
              if (url.isNotEmpty && url != 'about:blank') {
                settings.setHomepageUrl(url);
              }
            }
          },
          onPageFinished: (String url) async {
            if (mounted) {
              String title = await _webViewController.getTitle() ?? '';
              setState(() {
                _currentUrl = url;
                _pageTitle = title.isNotEmpty ? title : UrlUtils.extractDomain(url);
                _isLoading = false;
              });

              if (url.isNotEmpty && url != 'about:blank') {
                settings.setHomepageUrl(url);
              }

              // Notify native engine of page load and sync stats
              await NativeAdblockBridge.onMainPageLoaded(url);
              await settings.syncStatsFromNative();

              // Re-apply only the current applied volume boost without jumping or restarting the ramp
              final int currentAppliedBoost = _appliedVolPercentNotifier.value;
              if (currentAppliedBoost > 100) {
                settings.setVolumeBoostLive(currentAppliedBoost);
              }

              // Suppress JS popups silently & attach fullscreen video listener
              _webViewController.runJavaScript('''
                (function() {
                  try {
                    window.open = function() { return null; };
                    document.querySelectorAll('a[target="_blank"]').forEach(function(el) {
                      el.target = '_self';
                    });

                    function notifyFullscreenChange() {
                      var isFS = !!(document.fullscreenElement || document.webkitIsFullScreen || document.mozFullScreen || document.msFullscreenElement);
                      if (window.FullscreenChannel) {
                        window.FullscreenChannel.postMessage(isFS ? 'ENTER' : 'EXIT');
                      }
                    }

                    document.removeEventListener('fullscreenchange', notifyFullscreenChange);
                    document.removeEventListener('webkitfullscreenchange', notifyFullscreenChange);
                    document.addEventListener('fullscreenchange', notifyFullscreenChange);
                    document.addEventListener('webkitfullscreenchange', notifyFullscreenChange);
                  } catch(e) {}
                })();
              ''');
            }
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint(
              'WebResourceError (${error.errorCode}): ${error.description}'
              '${error.url != null ? ' [url: ${error.url}]' : ''}',
            );
          },
          onNavigationRequest: (NavigationRequest request) async {
            final currentSettings = Provider.of<BrowserSettings>(context, listen: false);
            final String targetUrl = request.url;

            // 1. First verify allowlist system
            bool isAllowedByDomain = AllowlistService.isUrlAllowed(targetUrl, currentSettings.allowedDomains);
            if (!isAllowedByDomain) {
              debugPrint('BLOCKED by allowlist: $targetUrl (mainFrame: ${request.isMainFrame})');
              currentSettings.incrementAdCount();
              return NavigationDecision.prevent;
            }

            // 2. Evaluate Centralized Native Navigation Engine (Schemes, Popup Policy, Redirect Loops & Ad Engine)
            final decision = await NativeAdblockBridge.evaluateNavigation(
              targetUrl: targetUrl,
              isMainFrame: request.isMainFrame,
              isUserGesture: true,
            );

            await currentSettings.syncStatsFromNative();

            if (decision['allowed'] == false) {
              debugPrint('BLOCKED by native engine: $targetUrl');
              return NavigationDecision.prevent;
            }

            // 3. Sanitize tracking parameters
            String cleanUrl = UrlUtils.sanitizeUrl(targetUrl);
            if (cleanUrl != targetUrl) {
              _webViewController.loadRequest(Uri.parse(cleanUrl));
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
        ),
      );

    if (_webViewController.platform is AndroidWebViewController) {
      if (kDebugMode) {
        AndroidWebViewController.enableDebugging(true);
      }
      final androidController = _webViewController.platform as AndroidWebViewController;
      androidController.setMediaPlaybackRequiresUserGesture(false);
      androidController.setUseWideViewPort(true);
      androidController.setTextZoom(100);
    }
  }

  void _toggleBars(BrowserSettings settings) {
    _autoHideTimer?.cancel();

    if (_isBarsVisible) {
      // Hide top/bottom bars immediately on tap
      setState(() {
        _isBarsVisible = false;
      });
    } else {
      // Show top/bottom bars, then auto-hide after delay
      setState(() {
        _isBarsVisible = true;
      });

      _autoHideTimer = Timer(Duration(seconds: settings.autoHideDelaySeconds), () {
        if (mounted) {
          setState(() {
            _isBarsVisible = false;
          });
        }
      });
    }
  }

  void _navigateToUrl(String rawUrl, {bool updatePersistent = true}) {
    final settings = Provider.of<BrowserSettings>(context, listen: false);
    String formattedUrl = UrlUtils.formatUrl(rawUrl);
    String sanitizedUrl = UrlUtils.sanitizeUrl(formattedUrl);

    if (!AllowlistService.isUrlAllowed(sanitizedUrl, settings.allowedDomains)) {
      return;
    }

    if (updatePersistent) {
      settings.setHomepageUrl(sanitizedUrl);
    }

    setState(() {
      _currentUrl = sanitizedUrl;
    });

    if (settings.isSecureDnsBlocked) {
      return;
    }

    _webViewController.loadRequest(Uri.parse(sanitizedUrl));
  }

  void _reloadPage() {
    final settings = Provider.of<BrowserSettings>(context, listen: false);
    if (settings.isSecureDnsBlocked) {
      return;
    }
    _webViewController.reload();
  }

  void _goHome() {
    final settings = Provider.of<BrowserSettings>(context, listen: false);
    _navigateToUrl(settings.homepageUrl, updatePersistent: false);
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<BrowserSettings>(context);
    final AppColors colors = context.colors;
    final bool isLight = Theme.of(context).brightness == Brightness.light;
    final double shadowAlpha = isLight ? 0.18 : 0.45;
    final screenSize = MediaQuery.of(context).size;
    final padding = MediaQuery.of(context).padding;
    final bool isSliderMode = settings.volumeControlMode == 'SLIDER';
    final bool isBrightnessMode = settings.menuControlMode == 'BRIGHTNESS';

    if (settings.isInitialized) {
      if (_lastVolumeControlMode == null) {
        _lastVolumeControlMode = settings.volumeControlMode;
      } else if (_lastVolumeControlMode != settings.volumeControlMode) {
        _lastVolumeControlMode = settings.volumeControlMode;
        _volumeSliderTimer?.cancel();
        if (settings.volumeControlMode == 'POSITION') {
          _volT = ((_targetVolPercent - 100) / 300.0).clamp(0.0, 1.0);
        }
        if (_showVolumeSlider) {
          _showVolumeSlider = false;
        }
      }
    }

    if (settings.isInitialized && _menuFabLoaded) {
      if (_lastMenuControlMode == null) {
        _lastMenuControlMode = settings.menuControlMode;
      } else if (_lastMenuControlMode != settings.menuControlMode) {
        final String newMode = settings.menuControlMode;
        _lastMenuControlMode = newMode;
        if (newMode == 'BRIGHTNESS') {
          final double startY =
              (_fabPosNotifier.value?.dy ?? (screenSize.height - settings.fabSize - 90.0))
                  .clamp(4.0, math.max(4.0, screenSize.height - settings.fabSize - 4.0));
          _menuT = _tFromY(startY, screenSize, settings.fabSize);
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _handleRuntimeMenuModeSwitch(newMode);
          }
        });
      }
    }

    final Offset computedVolOffset = isSliderMode
        ? _sliderOffsetFromFractions(_sliderXFrac, _sliderYFrac, screenSize, settings.volumeBtnSize)
        : _offsetFromFractions(
            _volT,
            _volXFrac,
            screenSize,
            settings.volumeBtnSize,
            defaultX: 8.0,
          );
    if (!_isDraggingVolFab && _volPosNotifier.value != computedVolOffset) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isDraggingVolFab && _volPosNotifier.value != computedVolOffset) {
          _volPosNotifier.value = computedVolOffset;
        }
      });
    }

    final Offset? computedMenuOffset = isBrightnessMode
        ? _offsetFromFractions(
            _menuT,
            _menuXFrac,
            screenSize,
            settings.fabSize,
            defaultX: screenSize.width - settings.fabSize - 8.0,
          )
        : null;
    if (isBrightnessMode &&
        !_isDraggingFab &&
        computedMenuOffset != null &&
        _fabPosNotifier.value != computedMenuOffset) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isDraggingFab && _fabPosNotifier.value != computedMenuOffset) {
          _fabPosNotifier.value = computedMenuOffset;
        }
      });
    }

    if (_showInternalRotationButton) {
      final Offset rotPos = _rotationButtonPos(
        _displayRotation,
        screenSize,
        settings.rotationBtnSize,
      );
      if (!_isDraggingFab &&
          !_isDraggingVolFab &&
          !_isDraggingTimerFab &&
          _lastResolvedRotPos != rotPos) {
        _lastResolvedRotPos = rotPos;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _showInternalRotationButton) {
            _resolveButtonsAgainstRotation(settings, screenSize);
          }
        });
      }
    } else {
      _lastResolvedRotPos = null;
    }

    if (settings.isInitialized && !_hasLoadedInitialUrl) {
      _hasLoadedInitialUrl = true;
      _lastSecureDnsRevision = settings.secureDnsRevision;
      if (settings.homepageUrl.isNotEmpty) {
        _currentUrl = settings.homepageUrl;
      }
      if (!settings.isSecureDnsBlocked) {
        _webViewController.loadRequest(Uri.parse(_currentUrl));
      }
    } else if (settings.isInitialized &&
        _lastSecureDnsRevision != settings.secureDnsRevision) {
      _lastSecureDnsRevision = settings.secureDnsRevision;
      if (!settings.isSecureDnsBlocked) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            if (_currentUrl.isNotEmpty && _currentUrl != 'about:blank') {
              _webViewController.loadRequest(Uri.parse(_currentUrl));
            } else {
              _webViewController.reload();
            }
          }
        });
      }
    }

    final String? autoDnsNotice =
        (settings.isInitialized &&
                settings.secureDnsEnabled &&
                !settings.isSecureDnsBlocked &&
                settings.secureDnsError != null)
            ? settings.secureDnsError
            : null;
    if (autoDnsNotice != null && autoDnsNotice != _lastShownSecureDnsNotice) {
      _lastShownSecureDnsNotice = autoDnsNotice;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final AppColors noticeColors = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              autoDnsNotice,
              style: TextStyle(color: noticeColors.text),
            ),
            backgroundColor: noticeColors.card,
            duration: const Duration(seconds: 4),
          ),
        );
      });
    } else if (autoDnsNotice == null) {
      _lastShownSecureDnsNotice = null;
    }

    _webViewController.setJavaScriptMode(
      settings.javaScriptEnabled ? JavaScriptMode.unrestricted : JavaScriptMode.disabled,
    );

    if (_lastDesktopMode != settings.desktopMode) {
      _lastDesktopMode = settings.desktopMode;
      _webViewController.setUserAgent(
        settings.desktopMode ? _desktopUserAgent : _mobileUserAgent,
      );
      _webViewController.reload();
    }

    return Listener(
      onPointerDown: (_) {
        NativeAdblockBridge.registerUserGesture();
      },
      child: Scaffold(
        backgroundColor: colors.background,
        body: SafeArea(
          top: false,
          bottom: false,
          left: false,
          right: false,
          child: Stack(
            children: [
              // 1. Main WebView Container
              Positioned.fill(
                child: Column(
                  children: [
                    // Dynamic Spacer for Top Bar (topInset + 42dp height)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeInOutCubic,
                      height: _isBarsVisible ? (padding.top + 42.0) : 0.0,
                    ),

                    if (_isLoading)
                      LinearProgressIndicator(
                        value: _loadingProgress / 100.0,
                        backgroundColor: colors.card,
                        valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
                        minHeight: 3,
                      ),

                    Expanded(
                      child: _isOffline
                          ? _buildOfflineScreen(context)
                          : (settings.isSecureDnsBlocked
                              ? _buildSecureDnsErrorScreen(context, settings)
                              : WebViewWidget(controller: _webViewController)),
                    ),

                    // Dynamic Spacer for Bottom Bar (40dp height)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeInOutCubic,
                      height: _isBarsVisible ? 40.0 : 0.0,
                    ),
                  ],
                ),
              ),

              // 2. Animated Top Bar (Slides UP out of view)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeInOutCubic,
                  offset: _isBarsVisible ? Offset.zero : const Offset(0, -1.2),
                  child: CustomToolbar(
                    currentUrl: _currentUrl,
                    onNavigate: _navigateToUrl,
                    onRefresh: _reloadPage,
                    onHome: _goHome,
                  ),
                ),
              ),

              // 3. Animated Bottom Bar (Slides DOWN out of view)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeInOutCubic,
                  offset: _isBarsVisible ? Offset.zero : const Offset(0, 1.2),
                  child: BottomStatusBar(pageTitle: _pageTitle),
                ),
              ),

              // 4. Moveable Floating Toggle Button (Ultra-smooth active drag LERP interpolation with multi-collision physics solver)
              ValueListenableBuilder<Offset?>(
                valueListenable: _fabPosNotifier,
                builder: (context, pos, child) {
                  final double fabSize = settings.fabSize;
                  final double defaultMenuX = screenSize.width - fabSize - 8.0;
                  final double defaultMenuY = screenSize.height - fabSize - 90.0;

                  final rawOffset = pos ?? Offset(defaultMenuX, defaultMenuY);
                  final fabOffset = isBrightnessMode
                      ? (_isDraggingFab
                          ? _clampToScreen(pos ?? computedMenuOffset!, screenSize, fabSize)
                          : computedMenuOffset!)
                      : _clampToScreen(rawOffset, screenSize, fabSize);

                  return AnimatedPositioned(
                    duration: _isDraggingFab ? Duration.zero : const Duration(milliseconds: 150),
                    curve: Curves.easeOutCubic,
                    left: fabOffset.dx,
                    top: fabOffset.dy,
                    child: AnimatedScale(
                      scale: _isDraggingFab ? 0.94 : 1.0,
                      duration: const Duration(milliseconds: 120),
                      curve: Curves.easeOut,
                      child: GestureDetector(
                        onScaleStart: (details) {
                          setState(() {
                            _isDraggingFab = true;
                          });
                          if (isBrightnessMode) {
                            _startFabOffset = computedMenuOffset!;
                            _fabPosNotifier.value = computedMenuOffset;
                          } else {
                            _startFabOffset = _fabPosNotifier.value ?? Offset(defaultMenuX, defaultMenuY);
                          }
                          _startFocalPoint = details.focalPoint;
                        },
                        onScaleUpdate: (details) {
                          final delta = details.focalPoint - _startFocalPoint;
                          final Offset targetOffset = Offset(
                            _startFabOffset.dx + delta.dx,
                            _startFabOffset.dy + delta.dy,
                          );

                          if (isBrightnessMode) {
                            final Offset clamped = _clampToScreen(targetOffset, screenSize, fabSize);
                            _menuT = _tFromY(clamped.dy, screenSize, fabSize);
                            _menuXFrac = screenSize.width > 0
                                ? (clamped.dx / screenSize.width).clamp(0.0, 1.0)
                                : 0.0;
                            _fabPosNotifier.value = clamped;
                            _sendBrightnessIfNeeded(_brightnessFromT(_menuT));
                          } else {
                            // Build obstacle list for physics collision solver
                            final double volSize = settings.volumeBtnSize;
                            final defaultVolPos = Offset(8.0, screenSize.height - volSize - 90.0);
                            final volPos = _clampToScreen(_volPosNotifier.value ?? defaultVolPos, screenSize, volSize);

                            final List<Map<String, dynamic>> obstacles = [
                              {'pos': volPos, 'size': volSize},
                            ];

                            if (settings.isKillTimerActive) {
                              final double timerSize = settings.fabSize.clamp(44.0, 58.0);
                              const Offset defaultTimerPos = Offset(12.0, 64.0);
                              final Offset timerPos = _clampToScreen(
                                _timerFabPosNotifier.value ?? defaultTimerPos,
                                screenSize,
                                timerSize,
                              );
                              obstacles.add({'pos': timerPos, 'size': timerSize});
                            }

                            if (_showInternalRotationButton) {
                              obstacles.add(_rotationObstacle(settings, screenSize));
                            }

                            final resolvedOffset = _resolveMultiCollision(
                              candidatePos: targetOffset,
                              candidateSize: fabSize,
                              obstacles: obstacles,
                              screenSize: screenSize,
                            );

                            final currentOffset = _fabPosNotifier.value ?? resolvedOffset;
                            final smoothedOffset = Offset.lerp(currentOffset, resolvedOffset, 0.55)!;
                            _fabPosNotifier.value = smoothedOffset;
                          }
                        },
                        onScaleEnd: (details) {
                          if (isBrightnessMode) {
                            final Offset finalMenuPos = _offsetFromFractions(
                              _menuT,
                              _menuXFrac,
                              screenSize,
                              fabSize,
                              defaultX: defaultMenuX,
                            );
                            final double finalXFrac = _menuXFrac ??
                                (screenSize.width > 0
                                    ? (finalMenuPos.dx / screenSize.width).clamp(0.0, 1.0)
                                    : 0.0);
                            _menuXFrac = finalXFrac;
                            _fabPosNotifier.value = finalMenuPos;
                            _sendBrightnessIfNeeded(_brightnessFromT(_menuT), force: true);
                            _saveMenuFabBrightnessPosition(_menuT, finalXFrac);
                            _resolveCollisionsAfterPositionDrag(
                              settings: settings,
                              screenSize: screenSize,
                              draggedIsMenu: true,
                              anchorPos: finalMenuPos,
                              anchorSize: fabSize,
                            );
                            setState(() {
                              _isDraggingFab = false;
                            });
                          } else {
                            setState(() {
                              _isDraggingFab = false;
                            });
                            final currentPos = _fabPosNotifier.value;
                            if (currentPos != null) {
                              _saveFabPosition(currentPos.dx, currentPos.dy);
                            }
                          }
                        },
                        onTap: () {
                          _toggleBars(settings);
                        },
                        child: Opacity(
                          opacity: settings.fabOpacity,
                          child: Material(
                            elevation: settings.fabOpacity > 0 ? 6 : 0,
                            shape: const CircleBorder(),
                            color: Colors.transparent,
                            child: Container(
                              width: fabSize,
                              height: fabSize,
                              decoration: BoxDecoration(
                                color: colors.card.withValues(alpha: settings.fabOpacity),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colors.accent.withValues(alpha: settings.fabOpacity),
                                  width: 1.5,
                                ),
                                boxShadow: settings.fabOpacity > 0
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: shadowAlpha),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Icon(
                                _isBarsVisible ? Icons.unfold_less : Icons.menu,
                                color: colors.text.withValues(alpha: settings.fabOpacity),
                                size: (fabSize * 0.46).clamp(18.0, 28.0),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

              // 5. App's Internal Floating Manual Rotation Button (Circular, Animated Rotation Spin, Icon Only)
              if (_showInternalRotationButton)
                Builder(
                  builder: (context) {
                    final Offset rotPos = _rotationButtonPos(
                      _displayRotation,
                      screenSize,
                      settings.rotationBtnSize,
                    );
                    return Positioned(
                      left: rotPos.dx,
                      top: rotPos.dy,
                      child: Opacity(
                        opacity: settings.rotationBtnOpacity,
                        child: GestureDetector(
                          onTap: () {
                            _internalRotationTimer?.cancel();
                            setState(() {
                              _showInternalRotationButton = false;
                            });
                            SystemChrome.setPreferredOrientations([_pendingTargetOrientationEnum]);
                          },
                          child: Material(
                            elevation: settings.rotationBtnOpacity > 0 ? 8 : 0,
                            shape: const CircleBorder(),
                            color: Colors.transparent,
                            child: Container(
                              width: settings.rotationBtnSize,
                              height: settings.rotationBtnSize,
                              decoration: BoxDecoration(
                                color: colors.card.withValues(alpha: settings.rotationBtnOpacity),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colors.accent.withValues(alpha: settings.rotationBtnOpacity),
                                  width: 1.5,
                                ),
                                boxShadow: settings.rotationBtnOpacity > 0
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: shadowAlpha),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: _ContinuousSpinIcon(
                                size: settings.rotationBtnSize,
                                color: colors.accent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),

              // 6. Draggable Floating Volume Booster Control ('SLIDER' popup mode or 'POSITION' drag-to-boost mode)
              ValueListenableBuilder<Offset?>(
                valueListenable: _volPosNotifier,
                builder: (context, pos, child) {
                  final double fabSize = settings.volumeBtnSize;
                  final Offset volOffset = _isDraggingVolFab
                      ? _clampToScreen(pos ?? computedVolOffset, screenSize, fabSize)
                      : computedVolOffset;
                  final bool sliderAbove = volOffset.dy > 135.0;
                  const double sliderW = 56.0;
                  const double sliderH = 125.0;
                  final double popupX = (volOffset.dx + (fabSize - sliderW) / 2.0)
                      .clamp(4.0, math.max(4.0, screenSize.width - sliderW - 4.0));
                  final double popupY = sliderAbove
                      ? (volOffset.dy - sliderH - 1.0).clamp(4.0, double.infinity)
                      : (volOffset.dy + fabSize + 1.0).clamp(4.0, math.max(4.0, screenSize.height - sliderH - 4.0));

                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (isSliderMode && _showVolumeSlider)
                        Positioned(
                          left: popupX,
                          top: popupY,
                          child: _buildVolumeSliderPopup(context, settings),
                        ),
                      AnimatedPositioned(
                        duration: _isDraggingVolFab ? Duration.zero : const Duration(milliseconds: 150),
                        curve: Curves.easeOutCubic,
                        left: volOffset.dx,
                        top: volOffset.dy,
                        child: AnimatedScale(
                          scale: _isDraggingVolFab ? 0.94 : 1.0,
                          duration: const Duration(milliseconds: 120),
                          curve: Curves.easeOut,
                          child: GestureDetector(
                            onScaleStart: (details) {
                              setState(() {
                                _isDraggingVolFab = true;
                              });
                              _startVolOffset = computedVolOffset;
                              _startVolFocalPoint = details.focalPoint;
                              _volPosNotifier.value = computedVolOffset;
                            },
                            onScaleUpdate: (details) {
                              final Offset delta = details.focalPoint - _startVolFocalPoint;
                              final Offset rawOffset = Offset(
                                _startVolOffset.dx + delta.dx,
                                _startVolOffset.dy + delta.dy,
                              );

                              if (isSliderMode) {
                                final double menuSize = settings.fabSize;
                                final Offset defaultMenuPos = Offset(
                                  screenSize.width - menuSize - 8.0,
                                  screenSize.height - menuSize - 90.0,
                                );
                                final Offset menuPos = _clampToScreen(
                                  _fabPosNotifier.value ?? defaultMenuPos,
                                  screenSize,
                                  menuSize,
                                );

                                final List<Map<String, dynamic>> obstacles = [
                                  {'pos': menuPos, 'size': menuSize},
                                ];

                                if (settings.isKillTimerActive) {
                                  final double timerSize = settings.fabSize.clamp(44.0, 58.0);
                                  const Offset defaultTimerPos = Offset(12.0, 64.0);
                                  final Offset timerPos = _clampToScreen(
                                    _timerFabPosNotifier.value ?? defaultTimerPos,
                                    screenSize,
                                    timerSize,
                                  );
                                  obstacles.add({'pos': timerPos, 'size': timerSize});
                                }

                                if (_showInternalRotationButton) {
                                  obstacles.add(_rotationObstacle(settings, screenSize));
                                }

                                final Offset resolvedOffset = _resolveMultiCollision(
                                  candidatePos: rawOffset,
                                  candidateSize: fabSize,
                                  obstacles: obstacles,
                                  screenSize: screenSize,
                                );
                                final Offset currentOffset = _volPosNotifier.value ?? resolvedOffset;
                                _volPosNotifier.value = Offset.lerp(currentOffset, resolvedOffset, 0.55)!;
                              } else {
                                final Offset clamped = _clampToScreen(rawOffset, screenSize, fabSize);
                                _volT = _tFromY(clamped.dy, screenSize, fabSize);
                                _volXFrac = screenSize.width > 0
                                    ? (clamped.dx / screenSize.width).clamp(0.0, 1.0)
                                    : 0.0;
                                _volPosNotifier.value = clamped;
                                _setTargetVolPercent(_volPercentFromT(_volT));
                              }
                            },
                            onScaleEnd: (details) {
                              if (isSliderMode) {
                                final Offset finalVolPos = _clampToScreen(
                                  _volPosNotifier.value ?? computedVolOffset,
                                  screenSize,
                                  fabSize,
                                );
                                _sliderXFrac = screenSize.width > 0
                                    ? (finalVolPos.dx / screenSize.width).clamp(0.0, 1.0)
                                    : 0.0;
                                _sliderYFrac = screenSize.height > 0
                                    ? (finalVolPos.dy / screenSize.height).clamp(0.0, 1.0)
                                    : 0.0;
                                _volPosNotifier.value = finalVolPos;
                                _saveVolFabSliderPosition(_sliderXFrac!, _sliderYFrac!);
                              } else {
                                final Offset finalVolPos = _offsetFromFractions(
                                  _volT,
                                  _volXFrac,
                                  screenSize,
                                  fabSize,
                                  defaultX: 8.0,
                                );
                                final double finalXFrac = _volXFrac ??
                                    (screenSize.width > 0 ? (finalVolPos.dx / screenSize.width).clamp(0.0, 1.0) : 0.0);

                                _volXFrac = finalXFrac;
                                _volPosNotifier.value = finalVolPos;
                                _saveVolFabPosition(_volT, finalXFrac);
                                settings.commitVolumeBoost(_targetVolPercent);
                                _resolveCollisionsAfterPositionDrag(
                                  settings: settings,
                                  screenSize: screenSize,
                                  draggedIsMenu: false,
                                  anchorPos: finalVolPos,
                                  anchorSize: fabSize,
                                );
                              }

                              setState(() {
                                _isDraggingVolFab = false;
                              });
                            },
                            onTap: isSliderMode
                                ? () {
                                    setState(() {
                                      _showVolumeSlider = !_showVolumeSlider;
                                    });
                                    if (_showVolumeSlider) {
                                      _startVolumeSliderTimer();
                                    } else {
                                      _volumeSliderTimer?.cancel();
                                    }
                                  }
                                : null,
                            child: Opacity(
                              opacity: settings.volumeBtnOpacity,
                              child: ValueListenableBuilder<int>(
                                valueListenable: _appliedVolPercentNotifier,
                                builder: (context, appliedPercent, child) {
                                  final bool isBoosted = appliedPercent > 100;
                                  final Color bgColor = (isBoosted
                                          ? colors.accent
                                          : colors.card)
                                      .withValues(alpha: settings.volumeBtnOpacity);
                                  final Color fgColor = (isBoosted
                                          ? colors.onAccent
                                          : colors.text)
                                      .withValues(alpha: settings.volumeBtnOpacity);

                                  return Material(
                                    elevation: settings.volumeBtnOpacity > 0 ? 8 : 0,
                                    shape: const CircleBorder(),
                                    color: Colors.transparent,
                                    child: Container(
                                      width: fabSize,
                                      height: fabSize,
                                      decoration: BoxDecoration(
                                        color: bgColor,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: colors.accent.withValues(alpha: settings.volumeBtnOpacity),
                                          width: 1.5,
                                        ),
                                        boxShadow: settings.volumeBtnOpacity > 0
                                            ? [
                                                BoxShadow(
                                                  color: Colors.black.withValues(alpha: shadowAlpha),
                                                  blurRadius: 8,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  isBoosted ? Icons.volume_up : Icons.volume_down,
                                                  color: fgColor,
                                                  size: (fabSize * 0.34).clamp(14.0, 20.0),
                                                ),
                                                Text(
                                                  '$appliedPercent%',
                                                  style: TextStyle(
                                                    color: fgColor,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: (fabSize * 0.22).clamp(9.0, 12.0),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),

              // 7. Draggable Floating Sleep / Kill App Timer Control (Circular countdown widget with liquid 120Hz physics)
              if (settings.isKillTimerActive)
                ValueListenableBuilder<Offset?>(
                  valueListenable: _timerFabPosNotifier,
                  builder: (context, pos, child) {
                    final double fabSize = settings.fabSize.clamp(44.0, 58.0);
                    final double defaultTimerX = 12.0;
                    final double defaultTimerY = 64.0;
                    final rawOffset = pos ?? Offset(defaultTimerX, defaultTimerY);
                    final timerOffset = _clampToScreen(rawOffset, screenSize, fabSize);

                    return AnimatedPositioned(
                      duration: _isDraggingTimerFab ? Duration.zero : const Duration(milliseconds: 150),
                      curve: Curves.easeOutCubic,
                      left: timerOffset.dx,
                      top: timerOffset.dy,
                      child: AnimatedScale(
                        scale: _isDraggingTimerFab ? 0.94 : 1.0,
                        duration: const Duration(milliseconds: 120),
                        curve: Curves.easeOut,
                        child: GestureDetector(
                          onScaleStart: (details) {
                            setState(() {
                              _isDraggingTimerFab = true;
                            });
                            _startTimerOffset = _timerFabPosNotifier.value ?? Offset(defaultTimerX, defaultTimerY);
                            _startTimerFocalPoint = details.focalPoint;
                          },
                          onScaleUpdate: (details) {
                            final delta = details.focalPoint - _startTimerFocalPoint;
                            var targetOffset = Offset(_startTimerOffset.dx + delta.dx, _startTimerOffset.dy + delta.dy);

                            // Build obstacle list for physics collision solver
                            final defaultMenuPos = Offset(screenSize.width - settings.fabSize - 8.0, screenSize.height - settings.fabSize - 90.0);
                            final menuPos = _clampToScreen(_fabPosNotifier.value ?? defaultMenuPos, screenSize, settings.fabSize);

                            final defaultVolPos = Offset(8.0, screenSize.height - settings.volumeBtnSize - 90.0);
                            final volPos = _clampToScreen(_volPosNotifier.value ?? defaultVolPos, screenSize, settings.volumeBtnSize);

                            final List<Map<String, dynamic>> obstacles = [
                              {'pos': menuPos, 'size': settings.fabSize},
                              {'pos': volPos, 'size': settings.volumeBtnSize},
                            ];

                            if (_showInternalRotationButton) {
                              obstacles.add(_rotationObstacle(settings, screenSize));
                            }

                            targetOffset = _resolveMultiCollision(
                              candidatePos: targetOffset,
                              candidateSize: fabSize,
                              obstacles: obstacles,
                              screenSize: screenSize,
                            );

                            final currentOffset = _timerFabPosNotifier.value ?? targetOffset;
                            final smoothedOffset = Offset.lerp(currentOffset, targetOffset, 0.55)!;
                            _timerFabPosNotifier.value = smoothedOffset;
                          },
                          onScaleEnd: (details) {
                            setState(() {
                              _isDraggingTimerFab = false;
                            });
                            final currentPos = _timerFabPosNotifier.value;
                            if (currentPos != null) {
                              _saveTimerFabPosition(currentPos.dx, currentPos.dy);
                            }
                          },
                          onTap: () {
                            _showTimerQuickDialog(context, settings);
                          },
                          child: Opacity(
                            opacity: settings.fabOpacity,
                            child: Material(
                              elevation: settings.fabOpacity > 0 ? 8 : 0,
                              shape: const CircleBorder(),
                              color: Colors.transparent,
                              child: Container(
                                width: fabSize,
                                height: fabSize,
                                decoration: BoxDecoration(
                                  color: colors.card.withValues(alpha: settings.fabOpacity),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.accent.withValues(alpha: settings.fabOpacity),
                                    width: 1.5,
                                  ),
                                  boxShadow: settings.fabOpacity > 0
                                      ? [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: shadowAlpha),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // Progress Ring around the edge
                                    SizedBox(
                                      width: fabSize - 4,
                                      height: fabSize - 4,
                                      child: CircularProgressIndicator(
                                        value: settings.killTimerProgress,
                                        strokeWidth: 2.5,
                                        backgroundColor: colors.text.withValues(alpha: 0.12),
                                        valueColor: AlwaysStoppedAnimation(colors.accent),
                                      ),
                                    ),
                                    // Countdown Timer Content
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 4.0),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.hourglass_top,
                                              size: 10,
                                              color: colors.accent.withValues(alpha: settings.fabOpacity),
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              settings.formattedKillTimerRemaining,
                                              style: TextStyle(
                                                color: colors.text.withValues(alpha: settings.fabOpacity),
                                                fontWeight: FontWeight.bold,
                                                fontSize: (fabSize * 0.22).clamp(9.0, 13.0),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTimerQuickDialog(BuildContext context, BrowserSettings settings) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Consumer<BrowserSettings>(
          builder: (consumerContext, liveSettings, child) {
            final AppColors colors = consumerContext.colors;
            return AlertDialog(
              backgroundColor: colors.card,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.timer_outlined, color: colors.accent),
                  const SizedBox(width: 8),
                  Text(
                    'Sleep Timer (Kill App)',
                    style: TextStyle(color: colors.text, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    liveSettings.formattedKillTimerRemaining,
                    style: TextStyle(
                      color: colors.accent,
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'App will automatically close when timer ends',
                    style: TextStyle(color: colors.textSecondary, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: liveSettings.killTimerProgress,
                      backgroundColor: colors.border,
                      valueColor: AlwaysStoppedAnimation(colors.accent),
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.accent,
                          side: BorderSide(color: colors.accent),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: () {
                          final currentMins = (liveSettings.killAppRemainingSeconds / 60).ceil();
                          liveSettings.startKillTimer(currentMins + 5);
                        },
                        child: const Text('+5 min', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.accent,
                          side: BorderSide(color: colors.accent),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: () {
                          final currentMins = (liveSettings.killAppRemainingSeconds / 60).ceil();
                          liveSettings.startKillTimer(currentMins + 15);
                        },
                        child: const Text('+15 min', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text('Dismiss', style: TextStyle(color: colors.textSecondary)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: colors.onAccent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.stop_circle_outlined, size: 16),
                  label: const Text('Cancel Timer', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () {
                    liveSettings.resetKillTimer();
                    Navigator.pop(dialogContext);
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildVolumeSliderPopup(BuildContext context, BrowserSettings settings) {
    final AppColors colors = context.colors;
    return Opacity(
      opacity: settings.volumeSliderOpacity,
      child: SizedBox(
        height: 125,
        width: 56,
        child: RotatedBox(
          quarterTurns: 3,
          child: SliderTheme(
            data: SliderThemeData(
              trackShape: const _ZeroPaddingSliderTrackShape(),
              overlayShape: SliderComponentShape.noOverlay,
              activeTrackColor: colors.accent,
              inactiveTrackColor: colors.text.withValues(alpha: 0.30),
              thumbColor: colors.accent,
              trackHeight: 7.0,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10.0),
            ),
            child: ValueListenableBuilder<double>(
              valueListenable: _sliderTargetNotifier,
              builder: (context, sliderVal, child) {
                return Slider(
                  value: sliderVal.clamp(100.0, 400.0),
                  min: 100.0,
                  max: 400.0,
                  divisions: 30,
                  onChanged: (val) {
                    _setTargetVolPercent(val.round());
                    _startVolumeSliderTimer();
                  },
                  onChangeEnd: (val) {
                    settings.commitVolumeBoost(val.round());
                    _startVolumeSliderTimer();
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecureDnsErrorScreen(
    BuildContext context,
    BrowserSettings settings,
  ) {
    final AppColors colors = context.colors;
    return Container(
      color: colors.background,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.dns_outlined,
              size: 72,
              color: colors.error,
            ),
            const SizedBox(height: 16),
            Text(
              'Secure DNS Unavailable',
              style: TextStyle(
                color: colors.text,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              settings.secureDnsError ??
                  'Secure DNS proxy could not start in Strict mode.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => settings.retrySecureDns(),
                  icon: Icon(Icons.refresh, color: colors.onAccent),
                  label: Text('Retry', style: TextStyle(color: colors.onAccent)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.onAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const SettingsScreen(),
                      ),
                    );
                  },
                  icon: Icon(Icons.settings, color: colors.accent),
                  label: Text('Open Settings', style: TextStyle(color: colors.accent)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: colors.accent),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineScreen(BuildContext context) {
    final AppColors colors = context.colors;
    return Container(
      color: colors.background,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.wifi_off,
              size: 72,
              color: colors.error,
            ),
            const SizedBox(height: 16),
            Text(
              'No Internet Connection',
              style: TextStyle(
                color: colors.text,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Please check your network settings and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _reloadPage,
              icon: Icon(Icons.refresh, color: colors.onAccent),
              label: Text('Try Again', style: TextStyle(color: colors.onAccent)),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accent,
                foregroundColor: colors.onAccent,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContinuousSpinIcon extends StatefulWidget {
  final double size;
  final Color color;
  const _ContinuousSpinIcon({required this.size, required this.color});

  @override
  State<_ContinuousSpinIcon> createState() => _ContinuousSpinIconState();
}

class _ContinuousSpinIconState extends State<_ContinuousSpinIcon> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: Icon(
        Icons.screen_rotation,
        color: widget.color,
        size: (widget.size * 0.52).clamp(18.0, 30.0),
      ),
    );
  }
}

class _ZeroPaddingSliderTrackShape extends RoundedRectSliderTrackShape {
  const _ZeroPaddingSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final double trackHeight = sliderTheme.trackHeight ?? 7.0;
    final double trackLeft = offset.dx;
    final double trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2.0;
    final double trackWidth = parentBox.size.width;
    return Rect.fromLTWH(trackLeft, trackTop, trackWidth, trackHeight);
  }
}
