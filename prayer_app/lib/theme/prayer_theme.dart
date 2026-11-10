import 'package:flutter/material.dart';

/// Shared tokens for the app's deliberately dark appearance.
abstract final class PrayerColors {
  static const background = Color(0xFF101824);
  static const surface = Color(0xFF1A2534);
  static const raised = Color(0xFF223142);
  static const gold = Color(0xFFE6BF79);
  static const green = Color(0xFFA4D9BC);
  static const text = Color(0xFFF6F3EC);
  static const secondary = Color(0xFFB2BECD);
  static const border = Color(0xFF344354);
  static const outline = Color(0xFF748499);
  static const muted = Color(0xFF9AAABC);
  static const error = Color(0xFFF0A49B);
}

/// Outfit carries the interface. Fraunces (soft) is kept for page titles and
/// section headings so the screens have a second, warmer voice.
abstract final class PrayerFonts {
  static const sans = 'Outfit';
  static const serif = 'Fraunces';
  static const tabular = [FontFeature.tabularFigures()];

  /// Page and section headings. [size] follows the type scale: 30 for page
  /// titles, 20 for section headings.
  static TextStyle heading(double size, {Color color = PrayerColors.text}) =>
      TextStyle(
        fontFamily: serif,
        fontSize: size,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: size >= 24 ? -.5 : -.2,
        color: color,
      );
}

abstract final class PrayerTheme {
  static final dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: PrayerColors.background,
    fontFamily: PrayerFonts.sans,
    visualDensity: VisualDensity.standard,
    colorScheme: const ColorScheme.dark(
      primary: PrayerColors.gold,
      onPrimary: PrayerColors.background,
      secondary: PrayerColors.green,
      onSecondary: PrayerColors.background,
      surface: PrayerColors.surface,
      onSurface: PrayerColors.text,
      onSurfaceVariant: PrayerColors.secondary,
      outline: PrayerColors.outline,
      error: PrayerColors.error,
    ),
    // One scale for the whole app: display 50, headline 30, title 18,
    // body 15, label 13, overline 11.
    textTheme: const TextTheme(
      displaySmall: TextStyle(
        fontSize: 50,
        height: 1,
        fontWeight: FontWeight.w600,
        letterSpacing: -1.4,
        color: PrayerColors.text,
      ),
      headlineLarge: TextStyle(
        fontFamily: PrayerFonts.serif,
        fontSize: 30,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -.5,
        color: PrayerColors.text,
      ),
      headlineMedium: TextStyle(
        fontFamily: PrayerFonts.serif,
        fontSize: 30,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -.5,
        color: PrayerColors.text,
      ),
      headlineSmall: TextStyle(
        fontFamily: PrayerFonts.serif,
        fontSize: 20,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -.2,
        color: PrayerColors.text,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: PrayerColors.text,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: PrayerColors.text,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        height: 1.45,
        color: PrayerColors.text,
      ),
      bodyMedium: TextStyle(
        fontSize: 15,
        height: 1.45,
        color: PrayerColors.secondary,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        height: 1.4,
        color: PrayerColors.secondary,
      ),
      labelLarge: TextStyle(
        fontSize: 16,
        height: 1.25,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: TextStyle(
        fontSize: 13,
        height: 1.35,
        fontWeight: FontWeight.w500,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        height: 1.4,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.3,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: PrayerColors.background,
      foregroundColor: PrayerColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: PrayerColors.secondary,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: PrayerColors.border,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: PrayerColors.gold,
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      minLeadingWidth: 24,
      iconColor: PrayerColors.secondary,
      titleTextStyle: TextStyle(
        fontFamily: PrayerFonts.sans,
        fontSize: 16,
        height: 1.4,
        color: PrayerColors.text,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: PrayerFonts.sans,
        fontSize: 13,
        height: 1.5,
        color: PrayerColors.secondary,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: PrayerColors.raised,
      contentTextStyle: const TextStyle(
        fontFamily: PrayerFonts.sans,
        fontSize: 15,
        color: PrayerColors.text,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PrayerColors.gold,
        foregroundColor: PrayerColors.background,
        disabledBackgroundColor: PrayerColors.raised,
        disabledForegroundColor: PrayerColors.muted,
        minimumSize: const Size(double.infinity, 56),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PrayerColors.text,
        minimumSize: const Size(double.infinity, 56),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        side: const BorderSide(color: PrayerColors.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: PrayerColors.gold,
        minimumSize: const Size(48, 48),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PrayerColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      hintStyle: const TextStyle(color: PrayerColors.muted, fontSize: 15),
      labelStyle: const TextStyle(color: PrayerColors.secondary),
      floatingLabelStyle: const TextStyle(color: PrayerColors.gold),
      prefixIconColor: PrayerColors.secondary,
      suffixIconColor: PrayerColors.secondary,
      errorMaxLines: 3,
      helperMaxLines: 3,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PrayerColors.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PrayerColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: PrayerColors.gold, width: 2),
      ),
    ),
  );
}
