import 'dart:ui' as ui;

import 'package:flutter/services.dart';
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
    testWidgets(
      '${artwork.name} background matches the bright ground through the image edge',
      (tester) async {
        await tester.runAsync(() async {
          final asset = await rootBundle.load(artwork.asset);
          final codec = await ui.instantiateImageCodec(
            asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
          );
          final image = (await codec.getNextFrame()).image;
          try {
            final pixels = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            for (final sampleTop in [.816, .94]) {
              final channels = [<int>[], <int>[], <int>[]];
              // Sample open sand beside the Kaaba and the lower image edge.
              for (var x = 0; x <= 10; x++) {
                for (var y = 0; y <= 10; y++) {
                  final px = (image.width * (.6 + .03 * x)).floor();
                  final py = (image.height * (sampleTop + .002 * y)).floor();
                  final offset = (py * image.width + px) * 4;
                  for (var channel = 0; channel < 3; channel++) {
                    channels[channel].add(pixels.getUint8(offset + channel));
                  }
                }
              }
              final background = [
                palette.background.r,
                palette.background.g,
                palette.background.b,
              ];
              for (var channel = 0; channel < 3; channel++) {
                channels[channel].sort();
                final ground = channels[channel][channels[channel].length ~/ 2];
                expect(
                  (background[channel] * 255 - ground).abs(),
                  lessThanOrEqualTo(12),
                  reason:
                      '${artwork.name} must keep the bright ground colour continuous through the image edge',
                );
              }
            }
          } finally {
            image.dispose();
            codec.dispose();
          }
        });
      },
    );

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
