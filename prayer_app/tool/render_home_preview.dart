// Run: flutter test tool/render_home_preview.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/screens/post_login_screen.dart';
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
    });
    final boundary = GlobalKey();
    final controller = HomeFixture();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: PrayerTheme.dark,
          home: PostLoginScreen(controller: controller),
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
    for (final scene in {'daytime': 12, 'night': 20}.entries) {
      controller.setTime(DateTime(2026, 10, 8, scene.value));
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
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
