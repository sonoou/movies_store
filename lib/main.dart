import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'models/browser_config.dart';
import 'models/browser_settings.dart';
import 'screens/browser_screen.dart';
import 'theme/app_colors.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SecureBrowserApp());
}

ThemeData _buildMonochromeTheme(Brightness brightness, AppColors colors) {
  final ColorScheme colorScheme = ColorScheme(
    brightness: brightness,
    primary: colors.accent,
    onPrimary: colors.onAccent,
    primaryContainer: colors.card,
    onPrimaryContainer: colors.text,
    secondary: colors.accent,
    onSecondary: colors.onAccent,
    secondaryContainer: colors.card,
    onSecondaryContainer: colors.text,
    tertiary: colors.accent,
    onTertiary: colors.onAccent,
    error: colors.error,
    onError: colors.onAccent,
    surface: colors.card,
    onSurface: colors.text,
    surfaceContainerLowest: colors.background,
    surfaceContainerLow: colors.card,
    surfaceContainer: colors.card,
    surfaceContainerHigh: colors.card,
    surfaceContainerHighest: colors.card,
    onSurfaceVariant: colors.textSecondary,
    outline: colors.border,
    outlineVariant: colors.border,
    surfaceTint: Colors.transparent,
    inverseSurface: colors.text,
    onInverseSurface: colors.background,
    inversePrimary: colors.background,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    extensions: [colors],
    scaffoldBackgroundColor: colors.background,
    dividerColor: colors.border,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.card,
      foregroundColor: colors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: IconThemeData(color: colors.text),
      titleTextStyle: TextStyle(
        color: colors.text,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    ),
    cardTheme: CardThemeData(
      color: colors.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border, width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titleTextStyle: TextStyle(
        color: colors.text,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
      contentTextStyle: TextStyle(
        color: colors.textSecondary,
        fontSize: 14,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: colors.card,
      surfaceTintColor: Colors.transparent,
      textStyle: TextStyle(color: colors.text, fontSize: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border, width: 1),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colors.border,
      thickness: 1,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return colors.onAccent;
        return colors.textHint;
      }),
      trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return colors.accent;
        return colors.border;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return colors.accent;
        return colors.textHint;
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: colors.accent,
      inactiveTrackColor: colors.border,
      thumbColor: colors.accent,
      overlayColor: colors.accent.withValues(alpha: 0.16),
      trackHeight: 3.0,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) return colors.accent;
          return Colors.transparent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) return colors.onAccent;
          return colors.textSecondary;
        }),
        iconColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) return colors.onAccent;
          return colors.textSecondary;
        }),
        side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colors.card,
      contentTextStyle: TextStyle(color: colors.text, fontSize: 13),
      actionTextColor: colors.accent,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.accent,
      linearTrackColor: colors.border,
      circularTrackColor: colors.border,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.accent,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.accent,
        foregroundColor: colors.onAccent,
        surfaceTintColor: Colors.transparent,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.accent,
        foregroundColor: colors.onAccent,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(color: colors.textHint),
      filled: true,
      fillColor: colors.background,
    ),
  );
}

class SecureBrowserApp extends StatelessWidget {
  const SecureBrowserApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => BrowserSettings(),
      child: MaterialApp(
        title: BrowserConfig.appName,
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.system,
        theme: _buildMonochromeTheme(Brightness.light, AppColors.light),
        darkTheme: _buildMonochromeTheme(Brightness.dark, AppColors.dark),
        builder: (BuildContext context, Widget? child) {
          final AppColors colors = context.colors;
          final bool isDark = Theme.of(context).brightness == Brightness.dark;
          final Brightness iconBrightness =
              isDark ? Brightness.light : Brightness.dark;

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: iconBrightness,
              statusBarBrightness:
                  isDark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: colors.background,
              systemNavigationBarIconBrightness: iconBrightness,
              systemNavigationBarContrastEnforced: false,
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
        home: const BrowserScreen(),
      ),
    );
  }
}
