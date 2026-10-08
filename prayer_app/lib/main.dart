import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/launch_screen.dart';
import 'theme/prayer_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
