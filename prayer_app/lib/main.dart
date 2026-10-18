import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'screens/launch_screen.dart';
import 'theme/prayer_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['timezone_finder boundary data'],
      'Time zone boundary data © OpenStreetMap contributors, available under '
      'the Open Database License (ODbL). Boundaries built by Timezone Boundary Builder.\n'
      'https://www.openstreetmap.org/copyright\n'
      'https://opendatacommons.org/licenses/odbl/1-0/\n'
      'https://github.com/evansiroky/timezone-boundary-builder',
    );
  });
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: PrayerColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prayer',
      debugShowCheckedModeBanner: false,
      theme: PrayerTheme.dark,
      home: const LaunchScreen(),
    );
  }
}
