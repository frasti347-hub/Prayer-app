import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/home_artwork.dart';

/// Colours for every page that shows the artwork, picked from the time of
/// day. The page is the artwork's ground colour; Delft Blue, Taupe and Earth
/// Yellow sit on top of it. Boxes are told apart by fill, never by borders.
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
    required this.action,
    required this.onAction,
    required this.brightness,
  });

  /// The artwork's ground, used for the page and the tab bar.
  final Color background;

  /// Normal boxes: a lighter tint of the ground.
  final Color surface;
  final Color text;
  final Color secondary;

  /// Links, icons and headings.
  final Color accent;

  /// Quiet fills: empty bars, off switches, icon tiles.
  final Color track;

  /// The one box per page that stands out, such as Home's next prayer.
  final Color selected;
  final Color error;

  /// Main buttons and switches that are on.
  final Color action;
  final Color onAction;
  final Brightness brightness;

  static const delft = Color(0xFF353B56);
  static const earthYellow = Color(0xFFFBB45E);
  static const cream = Color(0xFFF6F1EA);
  static const deep = Color(0xFF1C2032);

  /// Text on [selected] boxes.
  static const selectedText = cream;
  static const heroText = Color(0xFFFFF9EF);
  static const heroSurface = Color(0xFF203447);

  static const dawn = HomePalette(
    background: Color(0xFFCFA5A1),
    surface: Color(0xFFE2C5C1),
    text: Color(0xFF25222F),
    secondary: Color(0xFF43394A),
    accent: delft,
    track: Color(0x24353B56),
    selected: delft,
    error: Color(0xFF6A1620),
    action: delft,
    onAction: cream,
    brightness: Brightness.light,
  );

  static const daytime = HomePalette(
    background: Color(0xFFEDC589),
    surface: Color(0xFFF5E2BF),
    text: Color(0xFF262A3D),
    secondary: Color(0xFF4E4858),
    accent: delft,
    track: Color(0x24353B56),
    selected: delft,
    error: Color(0xFF7B2525),
    action: delft,
    onAction: cream,
    brightness: Brightness.light,
  );

  static const evening = HomePalette(
    background: Color(0xFFDA9766),
    surface: Color(0xFFE8C09D),
    text: Color(0xFF221E29),
    secondary: Color(0xFF45363A),
    accent: Color(0xFF2B3047),
    track: Color(0x29353B56),
    selected: delft,
    error: Color(0xFF400A10),
    action: delft,
    onAction: cream,
    brightness: Brightness.light,
  );

  static const night = HomePalette(
    background: Color(0xFF375773),
    surface: Color(0xFF2D4560),
    text: cream,
    secondary: Color(0xFFD6D0DC),
    // A lighter Earth Yellow, so small text stays readable on the ground.
    accent: Color(0xFFFCC57F),
    track: Color(0x591C2032),
    selected: delft,
    error: Color(0xFFFFB9AA),
    action: earthYellow,
    onAction: deep,
    brightness: Brightness.dark,
  );

  /// Inside a [selected] box: cream text with Earth Yellow.
  static const highlight = HomePalette(
    background: delft,
    surface: Color(0xFF3F4664),
    text: cream,
    secondary: Color(0xFFCFC8D6),
    accent: earthYellow,
    track: Color(0x24F6F1EA),
    selected: Color(0xFF2A2F45),
    error: Color(0xFFFFB9AA),
    action: earthYellow,
    onAction: deep,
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

  static HomePalette? maybeOf(BuildContext context) =>
      Theme.of(context).extension<HomePalette>();

  /// Thin dividers inside boxes.
  Color get line => secondary.withValues(alpha: .16);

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

  // Pages rebuild every minute; their theme only changes with the artwork.
  static final _themes = Expando<Map<HomePalette, ThemeData>>();

  ThemeData theme(ThemeData base) =>
      (_themes[base] ??= {})[this] ??= _theme(base);

  ThemeData _theme(ThemeData base) {
    // A filled border, so a field's label floats inside its box. An outline
    // with no line left the label hanging on an edge that is not drawn.
    final noBorder = UnderlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    );
    // On light grounds the knob is yellow on a Delft track; at night and in
    // Delft boxes the track is yellow with a deep knob.
    final knob = action == delft ? earthYellow : onAction;
    return base.copyWith(
      extensions: [
        ...base.extensions.values.where((e) => e is! HomePalette),
        this,
      ],
      brightness: brightness,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      colorScheme: base.colorScheme.copyWith(
        brightness: brightness,
        primary: action,
        onPrimary: onAction,
        secondary: selected,
        onSecondary: selectedText,
        surface: surface,
        onSurface: text,
        onSurfaceVariant: secondary,
        surfaceContainerHighest: surface,
        error: error,
        outline: secondary.withValues(alpha: .5),
        outlineVariant: line,
      ),
      textTheme: base.textTheme
          .apply(bodyColor: text, displayColor: text)
          .copyWith(
            bodyMedium: base.textTheme.bodyMedium?.copyWith(color: secondary),
            bodySmall: base.textTheme.bodySmall?.copyWith(color: secondary),
          ),
      iconTheme: IconThemeData(color: secondary),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: Colors.transparent,
        foregroundColor: text,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: secondary,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          minimumSize: const Size(48, 48),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: base.filledButtonTheme.style?.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) ? track : action,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? secondary : onAction,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: base.outlinedButtonTheme.style?.copyWith(
          foregroundColor: WidgetStatePropertyAll(text),
          side: WidgetStatePropertyAll(
            BorderSide(color: secondary.withValues(alpha: .45)),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? knob
              : secondary.withValues(alpha: .75),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? action : track,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : secondary.withValues(alpha: .35),
        ),
      ),
      listTileTheme: base.listTileTheme.copyWith(
        iconColor: accent,
        textColor: text,
        titleTextStyle: base.listTileTheme.titleTextStyle?.copyWith(
          color: text,
        ),
        subtitleTextStyle: base.listTileTheme.subtitleTextStyle?.copyWith(
          color: secondary,
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: accent,
        collapsedIconColor: secondary,
        textColor: text,
        collapsedTextColor: text,
      ),
      dividerTheme: base.dividerTheme.copyWith(color: line),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: track,
        circularTrackColor: Colors.transparent,
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        fillColor: background.withValues(alpha: .55),
        labelStyle: TextStyle(color: secondary),
        floatingLabelStyle: TextStyle(color: accent),
        hintStyle: TextStyle(color: secondary, fontSize: 15),
        prefixIconColor: secondary,
        suffixIconColor: secondary,
        border: noBorder,
        enabledBorder: noBorder,
        disabledBorder: noBorder,
        focusedBorder: noBorder.copyWith(
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: surface,
      ),
    );
  }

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
    Color? action,
    Color? onAction,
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
    action: action ?? this.action,
    onAction: onAction ?? this.onAction,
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
      action: Color.lerp(action, other.action, t)!,
      onAction: Color.lerp(onAction, other.onAction, t)!,
      brightness: t < .5 ? brightness : other.brightness,
    );
  }
}
