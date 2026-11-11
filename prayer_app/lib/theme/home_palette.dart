import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/home_artwork.dart';

/// Installed only beneath the homepage, and selected from its displayed artwork.
@immutable
class HomePalette extends ThemeExtension<HomePalette> {
  const HomePalette({
    required this.background,
    required this.surface,
    required this.text,
    required this.secondary,
    required this.accent,
    required this.track,
    required this.selected,
    required this.error,
    required this.brightness,
  });

  final Color background;
  final Color surface;
  final Color text;
  final Color secondary;
  final Color accent;
  final Color track;
  final Color selected;
  final Color error;
  final Brightness brightness;

  static const selectedText = Color(0xFF20362D);
  static const heroText = Color(0xFFFFF9EF);
  static const heroSurface = Color(0xFF203447);

  static const dawn = HomePalette(
    background: Color(0xFFCFA5A1),
    surface: Color(0xFFE6CBC6),
    text: Color(0xFF2B2024),
    secondary: Color(0xFF47323A),
    accent: Color(0xFF5B2A3A),
    track: Color(0xFF8F6E70),
    selected: Color(0xFFC2CDB8),
    error: Color(0xFF6A1620),
    brightness: Brightness.light,
  );

  static const daytime = HomePalette(
    background: Color(0xFFEDC589),
    surface: Color(0xFFF3DEBA),
    text: Color(0xFF302D28),
    secondary: Color(0xFF504330),
    accent: Color(0xFF604016),
    track: Color(0xFF9A8465),
    selected: Color(0xFFB7C9AE),
    error: Color(0xFF7B2525),
    brightness: Brightness.light,
  );

  static const evening = HomePalette(
    background: Color(0xFFDA9766),
    surface: Color(0xFFE7BC99),
    text: Color(0xFF281F1D),
    secondary: Color(0xFF291D18),
    accent: Color(0xFF2D1B10),
    track: Color(0xFF80604F),
    selected: Color(0xFFB9C1A4),
    error: Color(0xFF400A10),
    brightness: Brightness.light,
  );

  static const night = HomePalette(
    background: Color(0xFF375773),
    surface: Color(0xFF30434F),
    text: Color(0xFFF6F3EC),
    secondary: Color(0xFFC0CDD3),
    accent: Color(0xFFF0CD8D),
    track: Color(0xFF647782),
    selected: Color(0xFFB0C8B6),
    error: Color(0xFFFFB9AA),
    brightness: Brightness.dark,
  );

  static HomePalette forAsset(String asset) {
    if (asset == HomeArtwork.dawn.asset) return dawn;
    if (asset == HomeArtwork.evening.asset) return evening;
    if (asset == HomeArtwork.night.asset) return night;
    return daytime;
  }

  static HomePalette of(BuildContext context) =>
      Theme.of(context).extension<HomePalette>()!;

  SystemUiOverlayStyle get systemOverlayStyle => SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light,
    statusBarBrightness: brightness,
    systemNavigationBarColor: background,
    systemNavigationBarIconBrightness: brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light,
  );

  // Home rebuilds every minute; its theme only changes with the artwork.
  static final _themes = Expando<Map<HomePalette, ThemeData>>();

  ThemeData theme(ThemeData base) =>
      (_themes[base] ??= {})[this] ??= _theme(base);

  ThemeData _theme(ThemeData base) => base.copyWith(
    extensions: [...base.extensions.values, this],
    brightness: brightness,
    scaffoldBackgroundColor: background,
    colorScheme: base.colorScheme.copyWith(
      brightness: brightness,
      primary: accent,
      onPrimary: surface,
      secondary: selected,
      onSecondary: selectedText,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: secondary,
      error: error,
      outline: accent,
    ),
    textTheme: base.textTheme.apply(bodyColor: text, displayColor: text),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        minimumSize: const Size(48, 48),
      ),
    ),
  );

  @override
  HomePalette copyWith({
    Color? background,
    Color? surface,
    Color? text,
    Color? secondary,
    Color? accent,
    Color? track,
    Color? selected,
    Color? error,
    Brightness? brightness,
  }) => HomePalette(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    text: text ?? this.text,
    secondary: secondary ?? this.secondary,
    accent: accent ?? this.accent,
    track: track ?? this.track,
    selected: selected ?? this.selected,
    error: error ?? this.error,
    brightness: brightness ?? this.brightness,
  );

  @override
  HomePalette lerp(HomePalette? other, double t) {
    if (other == null) return this;
    return HomePalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      text: Color.lerp(text, other.text, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      track: Color.lerp(track, other.track, t)!,
      selected: Color.lerp(selected, other.selected, t)!,
      error: Color.lerp(error, other.error, t)!,
      brightness: t < .5 ? brightness : other.brightness,
    );
  }
}
