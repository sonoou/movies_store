import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/browser_config.dart';

class MenuHowToAnimation extends StatefulWidget {
  final String mode;

  const MenuHowToAnimation({
    super.key,
    required this.mode,
  });

  @override
  State<MenuHowToAnimation> createState() => _MenuHowToAnimationState();
}

class _MenuHowToAnimationState extends State<MenuHowToAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool disable = MediaQuery.of(context).disableAnimations;
    if (disable != _disableAnimations || (!_controller.isAnimating && !disable)) {
      _disableAnimations = disable;
      if (_disableAnimations) {
        _controller.stop();
        _controller.value = 1.0;
      } else if (!_controller.isAnimating) {
        _controller.repeat();
      }
    }
  }

  @override
  void didUpdateWidget(covariant MenuHowToAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      if (_disableAnimations) {
        _controller.stop();
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
        _controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _seg(double t, double start, double end) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return ((t - start) / (end - start)).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final bool isBrightnessMode = widget.mode == 'BRIGHTNESS';
    final String caption = isBrightnessMode
        ? 'Drag the menu button up to brighten, down to dim. Tap still opens the menu.'
        : 'Tap to show or hide the bars. Drag it anywhere.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 170,
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isBrightnessMode
                  ? [
                      BrowserConfig.primaryColor.withValues(alpha: 0.85),
                      BrowserConfig.cardColor,
                      BrowserConfig.accentColor.withValues(alpha: 0.25),
                    ]
                  : [
                      BrowserConfig.backgroundColor,
                      BrowserConfig.cardColor,
                      BrowserConfig.primaryColor.withValues(alpha: 0.55),
                    ],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Faint video screen context
              Center(
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 64,
                  color: Colors.white.withValues(alpha: isBrightnessMode ? 0.18 : 0.07),
                ),
              ),
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final Size size = constraints.biggest;
                      final double t = _controller.value;
                      return isBrightnessMode
                          ? _buildBrightnessScene(size, t)
                          : _buildNormalScene(size, t);
                    },
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            caption,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNormalScene(Size size, double t) {
    const double btnSize = 36.0;
    const double topBarH = 22.0;
    const double bottomBarH = 18.0;

    final Offset cornerBR = Offset(
      size.width - btnSize - 18.0,
      size.height - btnSize - 24.0,
    );
    const Offset cornerTL = Offset(18.0, 22.0);

    // Timeline:
    // 0.00 - 0.10: finger moves onto bottom-right button
    // 0.10 - 0.18: tap 1 (scale + ripple) -> bars slide in
    // 0.16 - 0.42: bars visible
    // 0.42 - 0.50: tap 2 (scale + ripple) -> bars slide out
    // 0.60 - 0.88: drag button from bottom-right to top-left
    // 0.88 - 1.00: hold at top-left and finger fades out
    final double barIn = Curves.easeOutCubic.transform(_seg(t, 0.14, 0.26));
    final double barOut = Curves.easeInCubic.transform(_seg(t, 0.46, 0.58));
    final double barsVisible = (barIn - barOut).clamp(0.0, 1.0);
    final bool showCloseIcon = t >= 0.14 && t < 0.46;

    final double tap1 = _seg(t, 0.10, 0.18);
    final double tap2 = _seg(t, 0.42, 0.50);
    final double activeTap = tap1 > 0 && tap1 < 1
        ? tap1
        : (tap2 > 0 && tap2 < 1 ? tap2 : 0.0);

    final double dragProgress =
        Curves.easeInOutCubic.transform(_seg(t, 0.60, 0.88));
    final bool isDragging = t >= 0.58 && t <= 0.88;

    final Offset btnPos = Offset.lerp(cornerBR, cornerTL, dragProgress)!;
    final Offset btnCenter =
        Offset(btnPos.dx + btnSize / 2.0, btnPos.dy + btnSize / 2.0);

    final double scale = activeTap > 0
        ? 1.0 - 0.12 * math.sin(activeTap * math.pi)
        : (isDragging ? 0.94 : 1.0);
    final double rippleOpacity =
        activeTap > 0 ? (1.0 - activeTap) * 0.7 : 0.0;
    final double rippleRadius = 16.0 + 20.0 * activeTap;

    final Offset fingerStart = Offset(cornerBR.dx + 34.0, cornerBR.dy + 22.0);
    final Offset brCenter =
        Offset(cornerBR.dx + btnSize / 2.0, cornerBR.dy + btnSize / 2.0);

    Offset fingerPos;
    double fingerOpacity = 1.0;
    if (t < 0.10) {
      fingerPos = Offset.lerp(
        fingerStart,
        brCenter,
        Curves.easeInOut.transform(_seg(t, 0.0, 0.10)),
      )!;
      fingerOpacity = Curves.easeOut.transform(_seg(t, 0.0, 0.06));
    } else if (t < 0.60) {
      fingerPos = brCenter;
    } else if (t < 0.88) {
      fingerPos = btnCenter;
    } else {
      fingerPos = btnCenter;
      fingerOpacity = 1.0 - Curves.easeIn.transform(_seg(t, 0.88, 1.0));
    }

    return Stack(
      children: [
        // Mock Top Bar
        Positioned(
          left: 0,
          right: 0,
          top: -topBarH * (1.0 - barsVisible),
          child: Container(
            height: topBarH,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            color: BrowserConfig.primaryColor.withValues(alpha: 0.92),
            child: Row(
              children: [
                Icon(Icons.lock, size: 11, color: BrowserConfig.accentColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 11,
                    decoration: BoxDecoration(
                      color: BrowserConfig.backgroundColor.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.settings, size: 11, color: Colors.white70),
              ],
            ),
          ),
        ),

        // Mock Bottom Bar
        Positioned(
          left: 0,
          right: 0,
          bottom: -bottomBarH * (1.0 - barsVisible),
          child: Container(
            height: bottomBarH,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            color: BrowserConfig.cardColor.withValues(alpha: 0.95),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 90,
                  height: 6,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Container(
                  width: 34,
                  height: 6,
                  decoration: BoxDecoration(
                    color: BrowserConfig.accentColor.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Tap ripple
        if (rippleOpacity > 0.01)
          Positioned(
            left: btnCenter.dx - rippleRadius,
            top: btnCenter.dy - rippleRadius,
            child: IgnorePointer(
              child: Container(
                width: rippleRadius * 2,
                height: rippleRadius * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: BrowserConfig.accentColor.withValues(alpha: rippleOpacity),
                    width: 2.0,
                  ),
                ),
              ),
            ),
          ),

        // Menu FAB button
        Positioned(
          left: btnPos.dx,
          top: btnPos.dy,
          child: Transform.scale(
            scale: scale,
            child: _buildDemoMenuButton(
              size: btnSize,
              icon: showCloseIcon ? Icons.unfold_less : Icons.menu,
            ),
          ),
        ),

        // Finger indicator
        if (fingerOpacity > 0.01)
          Positioned(
            left: fingerPos.dx - 11.0,
            top: fingerPos.dy - 2.0,
            child: Opacity(
              opacity: fingerOpacity.clamp(0.0, 1.0),
              child: _buildFingerIcon(),
            ),
          ),
      ],
    );
  }

  Widget _buildBrightnessScene(Size size, double t) {
    const double btnSize = 38.0;
    const double topY = 18.0;
    final double bottomY = size.height - btnSize - 18.0;
    final double trackX = size.width * 0.5;
    final double btnX = trackX - btnSize / 2.0;

    // Timeline (0.0 -> 1.0 over 4.5s):
    // 0.00 - 0.14: finger fades in onto bottom button (dim screen)
    // 0.14 - 0.44: drag up -> dark overlay fades away (bright screen)
    // 0.44 - 0.58: hold near top (bright)
    // 0.58 - 0.86: drag back down -> overlay darkens again
    // 0.86 - 1.00: rest at bottom, finger fades out
    final double upProgress =
        Curves.easeInOutCubic.transform(_seg(t, 0.14, 0.44));
    final double downProgress =
        Curves.easeInOutCubic.transform(_seg(t, 0.58, 0.86));

    double level;
    if (t < 0.14) {
      level = 0.0;
    } else if (t < 0.44) {
      level = upProgress;
    } else if (t < 0.58) {
      level = 1.0;
    } else if (t < 0.86) {
      level = 1.0 - downProgress;
    } else {
      level = 0.0;
    }

    final double normY = (level * 0.85).clamp(0.0, 1.0);
    final double currentBtnY = bottomY - normY * (bottomY - topY);
    final double darkOverlayAlpha = (0.72 * (1.0 - level) + 0.04).clamp(0.0, 0.76);
    final bool isPressed = t >= 0.12 && t <= 0.86;

    final Offset btnCenter = Offset(trackX, currentBtnY + btnSize / 2.0);
    final Offset startFinger = Offset(trackX + 44.0, bottomY + btnSize / 2.0 + 4.0);
    Offset fingerPos;
    double fingerOpacity = 1.0;

    if (t < 0.14) {
      final double move = Curves.easeInOut.transform(_seg(t, 0.0, 0.14));
      fingerPos = Offset.lerp(startFinger, btnCenter, move)!;
      fingerOpacity = Curves.easeOut.transform(_seg(t, 0.0, 0.08));
    } else if (t < 0.86) {
      fingerPos = btnCenter;
    } else {
      fingerPos = btnCenter;
      fingerOpacity = 1.0 - Curves.easeIn.transform(_seg(t, 0.86, 1.0));
    }

    return Stack(
      children: [
        // Dark overlay simulating window brightness
        Positioned.fill(
          child: ColoredBox(
            color: Colors.black.withValues(alpha: darkOverlayAlpha),
          ),
        ),

        // Dotted vertical track
        Positioned(
          left: trackX - 1.5,
          top: topY + btnSize / 2.0,
          bottom: size.height - (bottomY + btnSize / 2.0),
          width: 3.0,
          child: const CustomPaint(
            painter: _MenuDottedTrackPainter(),
          ),
        ),

        // Bigger sun icon at top (icon only, no numbers)
        Positioned(
          left: trackX + btnSize / 2.0 + 10.0,
          top: topY + btnSize / 2.0 - 11.0,
          child: const Icon(
            Icons.wb_sunny,
            color: Colors.white70,
            size: 22,
          ),
        ),

        // Small sun icon at bottom (icon only, no numbers)
        Positioned(
          left: trackX + btnSize / 2.0 + 13.0,
          top: bottomY + btnSize / 2.0 - 7.0,
          child: const Icon(
            Icons.wb_sunny_outlined,
            color: Colors.white54,
            size: 14,
          ),
        ),

        // Menu FAB button (same look as real menu button: icon only, no numbers)
        Positioned(
          left: btnX,
          top: currentBtnY,
          child: Transform.scale(
            scale: isPressed ? 0.94 : 1.0,
            child: _buildDemoMenuButton(
              size: btnSize,
              icon: Icons.menu,
            ),
          ),
        ),

        // Finger indicator
        if (fingerOpacity > 0.01)
          Positioned(
            left: fingerPos.dx - 11.0,
            top: fingerPos.dy - 2.0,
            child: Opacity(
              opacity: fingerOpacity.clamp(0.0, 1.0),
              child: _buildFingerIcon(),
            ),
          ),
      ],
    );
  }

  Widget _buildDemoMenuButton({
    required double size,
    required IconData icon,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: BrowserConfig.cardColor.withValues(alpha: 0.92),
        shape: BoxShape.circle,
        border: Border.all(
          color: BrowserConfig.accentColor,
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        icon,
        color: BrowserConfig.textColor,
        size: (size * 0.46).clamp(16.0, 22.0),
      ),
    );
  }

  Widget _buildFingerIcon() {
    return Container(
      decoration: const BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(
        Icons.touch_app_rounded,
        color: BrowserConfig.textColor,
        size: 24,
      ),
    );
  }
}

class _MenuDottedTrackPainter extends CustomPainter {
  const _MenuDottedTrackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Colors.white38
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const double dash = 4.0;
    const double gap = 5.0;
    double y = 0.0;
    final double cx = size.width / 2.0;

    while (y < size.height) {
      final double endY = math.min(y + dash, size.height);
      canvas.drawLine(Offset(cx, y), Offset(cx, endY), paint);
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _MenuDottedTrackPainter oldDelegate) => false;
}
