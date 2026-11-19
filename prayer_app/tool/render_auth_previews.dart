// Run from prayer_app: flutter test tool/render_auth_previews.dart
// Exports the real Flutter widgets at phone size, using the SDK's Roboto fonts.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/config/supabase_config.dart';
import 'package:prayer_app/main.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('render auth screen previews', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({'onboarding_completed': true});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      }
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        File.fromUri(
          root.resolve(
            'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
          ),
        ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
      await icons.load();
    });

    final boundary = GlobalKey();
    final captures = <ui.Image>[];
    await tester.pumpWidget(
      RepaintBoundary(key: boundary, child: const MyApp()),
    );

    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        captures.add(image);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final output = File('build/auth_previews/$name.png');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    // The email screens are hidden in the app until email delivery is set up.
    SupabaseConfig.emailSignIn = true;
    await tester.pumpAndSettle();
    for (var page = 0; page < 3; page++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await capture('intro');
    await tester.tap(find.text('Sign up'));
    await capture('signup');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log in'));
    await capture('login');

    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFF101427), BlendMode.src);
      for (var i = 0; i < 3; i++) {
        canvas.drawImage(captures[i], Offset(24.0 + i * 804, 24), Paint());
      }
      final picture = recorder.endRecording();
      final sheet = await picture.toImage(2436, 1736);
      final bytes = await sheet.toByteData(format: ui.ImageByteFormat.png);
      await File('build/auth_previews/overview.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      sheet.dispose();
      picture.dispose();
      for (final image in captures) {
        image.dispose();
      }
    });
  });
}
