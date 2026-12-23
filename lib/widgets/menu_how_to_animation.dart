import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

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
    final AppColors colors = context.colors;
    final bool isLight = Theme.of(context).brightness == Brightness.light;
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
              color: colors.border,
              width: 1,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isBrightnessMode
                  ? [
                      colors.border,
                      colors.card,
                      colors.textSecondary.withValues(alpha: 0.35),
                    ]
                  : [
                      colors.background,
                      colors.card,
                      colors.border.withValues(alpha: 0.55),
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
                  color: colors.text.withValues(
                    alpha: isBrightnessMode ? 0.28 : 0.08,
                  ),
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
                          ? _buildBrightnessScene(size, t, colors, isLight)
                          : _buildNormalScene(size, t, colors, isLight);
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
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNormalScene(
    Size size,
    double t,
    AppColors colors,
    bool isLight,
  ) {
    const double btnSize = 36.0;
    const double topBarH = 22.0;
    const double bottomBarH = 18.0;

    final Offset cornerBR = Offset(
      size.width - btnSize - 18.0,
      size.height - btnSize - 24.0,
    );
    const Offset cornerTL = Offset(18.0, 22.0);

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
            decoration: BoxDecoration(
              color: colors.card.withValues(alpha: 0.96),
              border: Border(bottom: BorderSide(color: colors.border, width: 0.5)),
            ),
            child: Row(
              children: [
                Icon(Icons.lock, size: 11, color: colors.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 11,
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: colors.border, width: 0.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.settings, size: 11, color: colors.textSecondary),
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
            decoration: BoxDecoration(
              color: colors.card.withValues(alpha: 0.96),
              border: Border(top: BorderSide(color: colors.border, width: 0.5)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 90,
                  height: 6,
                  decoration: BoxDecoration(
                    color: colors.text.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Container(
                  width: 34,
                  height: 6,
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(alpha: 0.6),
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
                    color: colors.accent.withValues(alpha: rippleOpacity),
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
              colors: colors,
              isLight: isLight,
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
              child: _buildFingerIcon(colors.text, isLight),
            ),
          ),
      ],
    );
  }

  Widget _buildBrightnessScene(
    Size size,
    double t,
    AppColors colors,
    bool isLight,
  ) {
    const double btnSize = 38.0;
    const double topY = 18.0;
    final double bottomY = size.height - btnSize - 18.0;
    final double trackX = size.width * 0.5;
    final double btnX = trackX - btnSize / 2.0;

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

    // Keep track, sun icons, and finger readable against the dark overlay in both modes
    final double overlayBlend = ((darkOverlayAlpha - 0.04) / 0.72).clamp(0.0, 1.0);
    final Color foregroundOnOverlay = Color.lerp(
      colors.textSecondary,
      AppColors.dark.textSecondary,
      overlayBlend,
    )!;
    final Color trackColorOnOverlay = Color.lerp(
      colors.textHint,
      AppColors.dark.textHint,
      overlayBlend,
    )!;
    final Color fingerColorOnOverlay = Color.lerp(
      colors.text,
      AppColors.dark.text,
      overlayBlend,
    )!;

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
            color: AppColors.dark.background.withValues(alpha: darkOverlayAlpha),
          ),
        ),

        // Dotted vertical track
        Positioned(
          left: trackX - 1.5,
          top: topY + btnSize / 2.0,
          bottom: size.height - (bottomY + btnSize / 2.0),
          width: 3.0,
          child: CustomPaint(
            painter: _MenuDottedTrackPainter(color: trackColorOnOverlay),
          ),
        ),

        // Bigger sun icon at top (icon only, no numbers)
        Positioned(
          left: trackX + btnSize / 2.0 + 10.0,
          top: topY + btnSize / 2.0 - 11.0,
          child: Icon(
            Icons.wb_sunny,
            color: foregroundOnOverlay,
            size: 22,
          ),
        ),

        // Small sun icon at bottom (icon only, no numbers)
        Positioned(
          left: trackX + btnSize / 2.0 + 13.0,
          top: bottomY + btnSize / 2.0 - 7.0,
          child: Icon(
            Icons.wb_sunny_outlined,
            color: trackColorOnOverlay,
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
              colors: colors,
              isLight: isLight,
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
              child: _buildFingerIcon(fingerColorOnOverlay, isLight),
            ),
          ),
      ],
    );
  }

  Widget _buildDemoMenuButton({
    required double size,
    required IconData icon,
    required AppColors colors,
    required bool isLight,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.card.withValues(alpha: 0.92),
        shape: BoxShape.circle,
        border: Border.all(
          color: colors.accent,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isLight ? 0.18 : 0.45),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        icon,
        color: colors.text,
        size: (size * 0.46).clamp(16.0, 22.0),
      ),
    );
  }

  Widget _buildFingerIcon(Color color, bool isLight) {
    return Icon(
      Icons.touch_app_rounded,
      color: color,
      size: 24,
      shadows: [
        Shadow(
          color: Colors.black.withValues(alpha: isLight ? 0.18 : 0.54),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}

class _MenuDottedTrackPainter extends CustomPainter {
  final Color color;

  const _MenuDottedTrackPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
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
  bool shouldRepaint(covariant _MenuDottedTrackPainter oldDelegate) =>
      oldDelegate.color != color;
}
