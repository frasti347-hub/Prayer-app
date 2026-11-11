// Run: flutter test tool/render_home_preview.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/data/sky_cycle.dart';
import 'package:prayer_app/state/home_controller.dart';
import 'package:prayer_app/theme/prayer_theme.dart';

import '../test/support/home_fixture.dart';

void main() {
  testWidgets('render home layout with example data', (tester) async {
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
      final loader = FontLoader('Roboto');
      for (final weight in ['regular', 'medium', 'bold']) {
        loader.addFont(
          File.fromUri(
            root.resolve(
              'bin/cache/artifacts/material_fonts/roboto-$weight.ttf',
            ),
          ).readAsBytes().then(ByteData.sublistView),
        );
      }
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        File.fromUri(
          root.resolve(
            'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
          ),
        ).readAsBytes().then(ByteData.sublistView),
      );
      await icons.load();
      for (final (family, files) in [
        ('Outfit', ['Regular', 'Medium', 'SemiBold', 'Bold']),
        ('Fraunces', ['SemiBold']),
        ('SFRounded', ['SF-Pro-Rounded-Heavy']),
      ]) {
        final app = FontLoader(family);
        for (final file in files) {
          final name = file.startsWith('SF') ? file : '$family-$file';
          app.addFont(
            File('assets/fonts/$name.ttf')
                .readAsBytes()
                .then(ByteData.sublistView),
          );
        }
        await app.load();
      }
    });
    final boundary = GlobalKey();
    final controller = HomeFixture();
    controller.daylight = DaylightWindow(
      sunrise: DateTime(2026, 10, 8, 6, 12),
      sunset: DateTime(2026, 10, 8, 18, 3),
      previousSunset: DateTime(2026, 10, 7, 18, 4),
      nextSunrise: DateTime(2026, 10, 9, 6, 13),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: controller, onOpenGrid: () {}),
        ),
      ),
    );
    await tester.runAsync(
      () => precacheImage(
        AssetImage(controller.artwork.asset),
        tester.element(find.byType(PostLoginScreen)),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String filename) => tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final output = File('build/$filename.png');
      await output.parent.create(recursive: true);
      await output.writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await capture('home_preview');
    final press = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('home-grid-region'))),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 200));
    await capture('home_preview_pressed');
    await press.up();
    await tester.pumpAndSettle();
    void setScene(DateTime now) {
      controller.today = [
        for (final p in controller.today)
          HomePrayer(
            name: p.name,
            effectiveTime: p.effectiveTime,
            status: p.effectiveTime!.isBefore(now)
                ? PrayerStatus.confirmed
                : PrayerStatus.pending,
            responseBucket: p.effectiveTime!.isBefore(now)
                ? ResponseBucket.brightGreen
                : null,
          ),
      ];
      final future = controller.today
          .where((p) => !p.effectiveTime!.isBefore(now))
          .toList();
      controller.nextPrayer = future.isEmpty
          ? HomePrayer(
              name: PrayerName.fajr,
              effectiveTime: DateTime(2026, 10, 9, 5, 3),
            )
          : future.first;
      controller.setTime(now);
    }

    for (final scene in {
      'morning': 8,
      'daytime': 12,
      'evening': 17,
      'night': 22,
    }.entries) {
      final now = DateTime(2026, 10, 8, scene.value);
      setScene(now);
      await tester.pump();
      await tester.runAsync(
        () => precacheImage(
          AssetImage(controller.artwork.asset),
          tester.element(find.byType(PostLoginScreen)),
        ),
      );
      await tester.pumpAndSettle();
      await capture('home_preview_${scene.key}');
    }
    setScene(DateTime(2026, 10, 8, 12));
    for (final (label, size, textScale) in [
      ('small_phone', const Size(375, 812), 1.0),
      ('landscape', const Size(844, 390), 1.5),
      ('tablet', const Size(1024, 768), 1.0),
      ('large_text', const Size(390, 844), 3.2),
    ]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
      await capture('home_preview_$label');
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
