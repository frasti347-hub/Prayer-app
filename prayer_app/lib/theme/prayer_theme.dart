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

abstract final class PrayerTheme {
  static final dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: PrayerColors.background,
    fontFamily: 'Roboto',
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
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 36,
        height: 1.18,
        fontWeight: FontWeight.w400,
        letterSpacing: -1.3,
        color: PrayerColors.text,
      ),
      headlineMedium: TextStyle(
        fontSize: 30,
        height: 1.25,
        fontWeight: FontWeight.w400,
        letterSpacing: -.8,
        color: PrayerColors.text,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        height: 1.3,
        fontWeight: FontWeight.w500,
        letterSpacing: -.4,
        color: PrayerColors.text,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w500,
        color: PrayerColors.text,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 1.55,
        color: PrayerColors.text,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.55,
        color: PrayerColors.secondary,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.5,
        color: PrayerColors.secondary,
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: .2,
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
        fontFamily: 'Roboto',
        fontSize: 16,
        height: 1.4,
        color: PrayerColors.text,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 13,
        height: 1.5,
        color: PrayerColors.secondary,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: PrayerColors.raised,
      contentTextStyle: const TextStyle(color: PrayerColors.text),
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
      hintStyle: const TextStyle(color: PrayerColors.muted, fontSize: 14),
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
