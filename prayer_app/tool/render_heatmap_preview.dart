// Run: flutter test tool/render_heatmap_preview.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/data/prayer_history.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/screens/heatmap_screen.dart';
import 'package:prayer_app/state/heatmap_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

void main() {
  testWidgets('render empty and populated history layouts', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 28);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.runAsync(() async {
      final config = File('.dart_tool/package_config.json');
      final packages =
          jsonDecode(await config.readAsString())['packages'] as List;
      final flutter = packages.firstWhere((p) => p['name'] == 'flutter');
      final root = Directory.fromUri(
        config.uri.resolve(flutter['rootUri'] as String),
      ).parent.parent.uri;
      final text = FontLoader('Roboto');
      for (final weight in ['regular', 'medium', 'bold']) {
        text.addFont(
          File.fromUri(
            root.resolve(
              'bin/cache/artifacts/material_fonts/roboto-$weight.ttf',
            ),
          ).readAsBytes().then(ByteData.sublistView),
        );
      }
      await text.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        File.fromUri(
          root.resolve(
            'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
          ),
        ).readAsBytes().then(ByteData.sublistView),
      );
      await icons.load();
    });
    final boundary = GlobalKey();
    for (final populated in [false, true]) {
      // Preview-only outcomes are never written to any app database.
      final controller = HeatmapController(
        clock: () => DateTime(2026, 10, 16),
        loadPage: populated
            ? (from, through) async => PrayerHistoryPage(
                hasMore: false,
                records: [
                  for (var day = 1; day < 30; day++)
                    for (final prayer in PrayerName.values)
                      PrayerHistoryRecord(
                        date: DateTime(2026, 10, 16 - day),
                        prayer: prayer,
                        bucket:
                            ResponseBucket.values[(day + prayer.index * 2) %
                                ResponseBucket.values.length],
                      ),
                ],
              )
            : null,
        loadMissedCounts: populated
            ? () async => {
                PrayerName.fajr: 12,
                PrayerName.dhuhr: 3,
                PrayerName.asr: 5,
                PrayerName.maghrib: 2,
                PrayerName.isha: 8,
              }
            : null,
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: PrayerTheme.dark,
            home: HeatmapScreen(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final output = File(
          'build/heatmap_preview${populated ? '_example' : ''}.png',
        );
        await output.parent.create(recursive: true);
        await output.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
