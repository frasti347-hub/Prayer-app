import 'package:flutter/material.dart';

abstract final class PrayerColors {
  static const background = Color(0xFF151A33);
  static const surface = Color(0xFF262C4D);
  static const gold = Color(0xFFD9A54B);
  static const green = Color(0xFF3ED598);
  static const text = Color(0xFFFFFFFF);
  static const secondary = Color(0xFF9CA3C4);
  static const border = Color(0xFF3A405E);
  static const muted = Color(0xFF8189A8);
}

abstract final class PrayerTheme {
  static final dark = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: PrayerColors.background,
    fontFamily: 'Roboto',
    colorScheme: const ColorScheme.dark(
      primary: PrayerColors.gold,
      onPrimary: PrayerColors.background,
      secondary: PrayerColors.green,
      surface: PrayerColors.surface,
      onSurface: PrayerColors.text,
      error: PrayerColors.gold,
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 34,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -1.1,
      ),
      headlineMedium: TextStyle(
        fontSize: 30,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -.8,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.6),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.6,
        color: PrayerColors.secondary,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.6,
        color: PrayerColors.secondary,
      ),
      labelLarge: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: .2,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PrayerColors.gold,
        foregroundColor: PrayerColors.background,
        disabledBackgroundColor: const Color(0xFF353C56),
        disabledForegroundColor: const Color(0xFFA0A7BA),
        minimumSize: const Size(double.infinity, 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PrayerColors.text,
        minimumSize: const Size(double.infinity, 56),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        side: const BorderSide(color: PrayerColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
      fillColor: PrayerColors.background.withValues(alpha: .65),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      hintStyle: const TextStyle(color: PrayerColors.muted, fontSize: 14),
      prefixIconColor: PrayerColors.secondary,
      suffixIconColor: PrayerColors.secondary,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: PrayerColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: PrayerColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: PrayerColors.gold, width: 1.4),
      ),
    ),
  );
}
