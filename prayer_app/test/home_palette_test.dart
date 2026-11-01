import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/home_artwork.dart';
import 'package:prayer_app/theme/home_palette.dart';

double contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first > second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05);
}

void main() {
  for (final artwork in HomeArtwork.values) {
    final palette = HomePalette.forAsset(artwork.asset);
    test('${artwork.name} text remains readable on every home surface', () {
      for (final background in [palette.background, palette.surface]) {
        for (final ink in [palette.text, palette.secondary, palette.accent]) {
          expect(
            contrast(ink, background),
            greaterThanOrEqualTo(4.5),
            reason: '${artwork.name}: $ink on $background',
          );
        }
      }
      expect(
        contrast(palette.error, palette.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(HomePalette.selectedText, palette.selected),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(HomePalette.heroText, HomePalette.heroSurface),
        greaterThanOrEqualTo(4.5),
      );
    });
  }
}
