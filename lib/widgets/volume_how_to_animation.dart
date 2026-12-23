import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class VolumeHowToAnimation extends StatefulWidget {
  final String mode;

  const VolumeHowToAnimation({
    super.key,
    required this.mode,
  });

  @override
  State<VolumeHowToAnimation> createState() => _VolumeHowToAnimationState();
}

class _VolumeHowToAnimationState extends State<VolumeHowToAnimation>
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
  void didUpdateWidget(covariant VolumeHowToAnimation oldWidget) {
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
    final bool isSliderMode = widget.mode != 'POSITION';
    final String caption = isSliderMode
        ? 'Tap the volume button, then drag the slider'
        : 'Drag the volume button up or down. Top = 400%, bottom = 100%';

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
              colors: [
                colors.background,
                colors.card,
                colors.border.withValues(alpha: 0.55),
              ],
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Subtle faint play triangle for video screen context
              Center(
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 64,
                  color: colors.text.withValues(alpha: 0.08),
                ),
              ),
              AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final Size size = constraints.biggest;
                      final double t = _controller.value;
                      return isSliderMode
                          ? _buildSliderScene(size, t, colors, isLight)
                          : _buildPositionScene(size, t, colors, isLight);
                    },
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          caption,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildSliderScene(
    Size size,
    double t,
    AppColors colors,
    bool isLight,
  ) {
    const double btnSize = 40.0;
    final double btnX = size.width * 0.5 - btnSize / 2.0;
    final double btnY = size.height - btnSize - 14.0;
    final Offset btnCenter = Offset(btnX + btnSize / 2.0, btnY + btnSize / 2.0);

    const double sliderTop = 20.0;
    const double sliderHeight = 82.0;
    final double sliderBottom = sliderTop + sliderHeight;
    final double trackCenterX = btnCenter.dx;

    final double moveIn = Curves.easeInOut.transform(_seg(t, 0.0, 0.16));
    final double tapPhase = _seg(t, 0.16, 0.26);
    final double tapPress = math.sin(tapPhase * math.pi);
    final double btnScale = 1.0 - 0.12 * tapPress;
    final double rippleOpacity = tapPhase > 0 && tapPhase < 1 ? (1.0 - tapPhase) * 0.7 : 0.0;
    final double rippleRadius = 18.0 + 22.0 * tapPhase;

    final double sliderFadeIn = Curves.easeOut.transform(_seg(t, 0.24, 0.36));
    final double fadeOut = 1.0 - Curves.easeIn.transform(_seg(t, 0.86, 1.0));
    final double sliderOpacity = (sliderFadeIn * fadeOut).clamp(0.0, 1.0);

    final double toThumb = Curves.easeInOut.transform(_seg(t, 0.36, 0.46));
    final double dragProgress = Curves.easeInOutCubic.transform(_seg(t, 0.46, 0.72));

    // Percent goes from 100 to 300 (2/3 of 100..400 range)
    final double thumbNorm = (dragProgress * (200.0 / 300.0)).clamp(0.0, 1.0);
    final int percent = (100 + (200 * dragProgress)).round();
    final double thumbY = sliderBottom - thumbNorm * sliderHeight;

    final Offset startPos = Offset(btnCenter.dx + 48.0, btnCenter.dy - 8.0);
    Offset fingerPos;
    double fingerOpacity = 1.0;

    if (t < 0.16) {
      fingerPos = Offset.lerp(startPos, btnCenter, moveIn)!;
      fingerOpacity = Curves.easeOut.transform(_seg(t, 0.0, 0.08));
    } else if (t < 0.36) {
      fingerPos = btnCenter;
    } else if (t < 0.46) {
      fingerPos = Offset.lerp(btnCenter, Offset(trackCenterX, sliderBottom), toThumb)!;
    } else if (t < 0.86) {
      fingerPos = Offset(trackCenterX, thumbY);
    } else {
      fingerPos = Offset(trackCenterX, thumbY);
      fingerOpacity = fadeOut;
    }

    final bool isBoosted = percent > 100;

    return Stack(
      children: [
        // Ripple on tap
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

        // Vertical slider track
        if (sliderOpacity > 0.01)
          Positioned(
            left: trackCenterX - 18.0,
            top: sliderTop - 10.0,
            child: Opacity(
              opacity: sliderOpacity,
              child: SizedBox(
                width: 36.0,
                height: sliderHeight + 20.0,
                child: CustomPaint(
                  painter: _DemoVerticalSliderPainter(
                    norm: thumbNorm,
                    accentColor: colors.accent,
                    inactiveTrackColor: colors.text.withValues(alpha: 0.30),
                    thumbBorderColor: colors.onAccent.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),

        // Volume circular button
        Positioned(
          left: btnX,
          top: btnY,
          child: Transform.scale(
            scale: btnScale,
            child: _buildDemoVolumeButton(
              size: btnSize,
              percent: percent,
              isBoosted: isBoosted,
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
              child: _buildFingerIcon(colors, isLight),
            ),
          ),
      ],
    );
  }

  Widget _buildPositionScene(
    Size size,
    double t,
    AppColors colors,
    bool isLight,
  ) {
    const double btnSize = 40.0;
    const double topY = 18.0;
    final double bottomY = size.height - btnSize - 18.0;
    final double trackX = size.width * 0.5;
    final double btnX = trackX - btnSize / 2.0;

    final double upProgress = Curves.easeInOutCubic.transform(_seg(t, 0.14, 0.44));
    final double downProgress = Curves.easeInOutCubic.transform(_seg(t, 0.58, 0.86));

    double dragLevel;
    if (t < 0.14) {
      dragLevel = 0.0;
    } else if (t < 0.44) {
      dragLevel = upProgress;
    } else if (t < 0.58) {
      dragLevel = 1.0;
    } else if (t < 0.86) {
      dragLevel = 1.0 - downProgress;
    } else {
      dragLevel = 0.0;
    }

    // Move up to 2/3 of track (300% on 100..400% scale)
    final double normY = dragLevel * (200.0 / 300.0);
    final double currentBtnY = bottomY - normY * (bottomY - topY);
    final int percent = (100 + (200 * dragLevel)).round();
    final bool isBoosted = percent > 100;
    final bool isPressed = t >= 0.12 && t <= 0.86;

    final Offset btnCenter = Offset(trackX, currentBtnY + btnSize / 2.0);
    final Offset startFinger = Offset(trackX + 46.0, bottomY + btnSize / 2.0 + 4.0);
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
        // Dotted vertical track
        Positioned(
          left: trackX - 1.5,
          top: topY + btnSize / 2.0,
          bottom: size.height - (bottomY + btnSize / 2.0),
          width: 3.0,
          child: CustomPaint(
            painter: _DottedTrackPainter(color: colors.textHint),
          ),
        ),

        // 400% top label
        Positioned(
          left: trackX + btnSize / 2.0 + 10.0,
          top: topY + btnSize / 2.0 - 8.0,
          child: Text(
            '400%',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        // 100% bottom label
        Positioned(
          left: trackX + btnSize / 2.0 + 10.0,
          top: bottomY + btnSize / 2.0 - 8.0,
          child: Text(
            '100%',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        // Draggable demo volume button
        Positioned(
          left: btnX,
          top: currentBtnY,
          child: Transform.scale(
            scale: isPressed ? 0.94 : 1.0,
            child: _buildDemoVolumeButton(
              size: btnSize,
              percent: percent,
              isBoosted: isBoosted,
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
              child: _buildFingerIcon(colors, isLight),
            ),
          ),
      ],
    );
  }

  Widget _buildDemoVolumeButton({
    required double size,
    required int percent,
    required bool isBoosted,
    required AppColors colors,
    required bool isLight,
  }) {
    final Color fillColor = (isBoosted ? colors.accent : colors.card)
        .withValues(alpha: 0.92);
    final Color fgColor = isBoosted ? colors.onAccent : colors.text;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fillColor,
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
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isBoosted ? Icons.volume_up : Icons.volume_down,
                  color: fgColor,
                  size: 14,
                ),
                Text(
                  '$percent%',
                  style: TextStyle(
                    color: fgColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFingerIcon(AppColors colors, bool isLight) {
    return Icon(
      Icons.touch_app_rounded,
      color: colors.text,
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

class _DemoVerticalSliderPainter extends CustomPainter {
  final double norm;
  final Color accentColor;
  final Color inactiveTrackColor;
  final Color thumbBorderColor;

  const _DemoVerticalSliderPainter({
    required this.norm,
    required this.accentColor,
    required this.inactiveTrackColor,
    required this.thumbBorderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2.0;
    const double topPad = 10.0;
    final double bottomPad = size.height - 10.0;
    final double trackHeight = bottomPad - topPad;
    const double trackWidth = 6.0;

    final RRect bgTrack = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, size.height / 2.0),
        width: trackWidth,
        height: trackHeight,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(bgTrack, Paint()..color = inactiveTrackColor);

    final double thumbY = bottomPad - norm.clamp(0.0, 1.0) * trackHeight;
    final RRect activeTrack = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        cx - trackWidth / 2.0,
        thumbY,
        cx + trackWidth / 2.0,
        bottomPad,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(activeTrack, Paint()..color = accentColor);

    canvas.drawCircle(
      Offset(cx, thumbY),
      8.0,
      Paint()..color = accentColor,
    );
    canvas.drawCircle(
      Offset(cx, thumbY),
      8.0,
      Paint()
        ..color = thumbBorderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _DemoVerticalSliderPainter oldDelegate) {
    return oldDelegate.norm != norm ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.inactiveTrackColor != inactiveTrackColor ||
        oldDelegate.thumbBorderColor != thumbBorderColor;
  }
}

class _DottedTrackPainter extends CustomPainter {
  final Color color;

  const _DottedTrackPainter({required this.color});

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
  bool shouldRepaint(covariant _DottedTrackPainter oldDelegate) =>
      oldDelegate.color != color;
}
