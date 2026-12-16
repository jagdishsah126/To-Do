import 'package:flutter/material.dart';
import 'package:personal_todo/domain/app_settings.dart';

/// Builds the light or dark application theme from the user's settings.
ThemeData buildAppTheme({
  required AppSettings settings,
  required Brightness brightness,
}) {
  final accent = Color(settings.accentColor);
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
    primary: accent,
  );
  final isDark = brightness == Brightness.dark;
  final base = ThemeData(
    colorScheme: scheme,
    brightness: brightness,
    useMaterial3: true,
  );
  final onAccent =
      accent.computeLuminance() > 0.55 ? Colors.black : Colors.white;

  return base.copyWith(
    scaffoldBackgroundColor:
        isDark ? const Color(0xFF0A0E1A) : const Color(0xFFF6F7FB),
    textTheme: base.textTheme.apply(
      fontSizeFactor: settings.fontSize,
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ),
    appBarTheme: AppBarTheme(
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: isDark ? const Color(0xFF141A27) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accent, width: 2),
      ),
      filled: true,
      fillColor: isDark ? const Color(0xFF141A27) : Colors.white,
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 0,
      height: settings.isCompact ? 64 : 72,
      backgroundColor: isDark ? const Color(0xFF0F1420) : Colors.white,
      indicatorColor: accent.withValues(alpha: 0.2),
      labelBehavior: settings.isCompact
          ? NavigationDestinationLabelBehavior.alwaysHide
          : NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        return TextStyle(
          fontSize: 12 * settings.fontSize,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.normal,
          color: states.contains(WidgetState.selected)
              ? accent
              : scheme.onSurfaceVariant,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        return IconThemeData(
          color: states.contains(WidgetState.selected)
              ? accent
              : scheme.onSurfaceVariant,
        );
      }),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: onAccent,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: 0.6),
      thickness: 1,
    ),
    chipTheme: base.chipTheme.copyWith(
      selectedColor: accent.withValues(alpha: 0.22),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? const Color(0xFF232A3A) : scheme.inverseSurface,
      contentTextStyle: TextStyle(
        color: isDark ? Colors.white : scheme.onInverseSurface,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    visualDensity:
        settings.isCompact ? VisualDensity.compact : VisualDensity.standard,
  );
}
