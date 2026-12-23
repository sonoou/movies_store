import 'package:flutter/material.dart';

@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color background;
  final Color card;
  final Color border;
  final Color text;
  final Color textSecondary;
  final Color textHint;
  final Color accent;
  final Color onAccent;
  final Color error;
  final Color warning;

  const AppColors({
    required this.background,
    required this.card,
    required this.border,
    required this.text,
    required this.textSecondary,
    required this.textHint,
    required this.accent,
    required this.onAccent,
    required this.error,
    required this.warning,
  });

  static const AppColors dark = AppColors(
    background: Color(0xFF000000),
    card: Color(0xFF121212),
    border: Color(0xFF2A2A2A),
    text: Color(0xFFFFFFFF),
    textSecondary: Color(0xB3FFFFFF),
    textHint: Color(0x73FFFFFF),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF000000),
    error: Color(0xFFFF6B6B),
    warning: Color(0xFFFF9800),
  );

  static const AppColors light = AppColors(
    background: Color(0xFFFFFFFF),
    card: Color(0xFFF2F2F2),
    border: Color(0xFFD9D9D9),
    text: Color(0xFF000000),
    textSecondary: Color(0xB3000000),
    textHint: Color(0x73000000),
    accent: Color(0xFF000000),
    onAccent: Color(0xFFFFFFFF),
    error: Color(0xFFD32F2F),
    warning: Color(0xFFE65100),
  );

  @override
  AppColors copyWith({
    Color? background,
    Color? card,
    Color? border,
    Color? text,
    Color? textSecondary,
    Color? textHint,
    Color? accent,
    Color? onAccent,
    Color? error,
    Color? warning,
  }) {
    return AppColors(
      background: background ?? this.background,
      card: card ?? this.card,
      border: border ?? this.border,
      text: text ?? this.text,
      textSecondary: textSecondary ?? this.textSecondary,
      textHint: textHint ?? this.textHint,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      error: error ?? this.error,
      warning: warning ?? this.warning,
    );
  }

  @override
  AppColors lerp(covariant ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textHint: Color.lerp(textHint, other.textHint, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      error: Color.lerp(error, other.error, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

extension AppColorsX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
