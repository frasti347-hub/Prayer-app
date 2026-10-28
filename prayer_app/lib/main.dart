import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'screens/launch_screen.dart';
import 'screens/intro_screen.dart';
import 'screens/post_login_screen.dart';
import 'screens/password_recovery_screen.dart';
import 'config/supabase_config.dart';
import 'services/auth_service.dart';
import 'services/backend_services.dart';
import 'theme/prayer_theme.dart';
import 'data/database_helper.dart';
import 'services/alarm_background.dart';
import 'services/app_clock.dart';
import 'services/app_route_observer.dart';
import 'services/prayer_alarm_service.dart';
import 'services/prayer_schedule_service.dart';

@pragma('vm:entry-point')
Future<void> alarmBackgroundMain() => runAlarmBackground();

Future<void> main() async {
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
  await BackendServices.initialize(SupabaseConfig.fromEnvironment);
  if (PrayerAlarmService.supported) {
    final alarms = PrayerAlarmService.instance;
    PrayerScheduleService.instance.beforeScheduleChange = alarms.flush;
    PrayerScheduleService.instance.onSchedulesChanged = () async {
      await alarms.reconcile();
    };
    try {
      await DatabaseHelper.instance.database;
      await alarms.syncUser();
      await alarms.flush();
      // Populate a rolling week before displaying the app, without requesting GPS.
      final settings = await DatabaseHelper.instance.getCalculationSettings();
      if (settings != null) {
        await PrayerScheduleService.instance.buildSchedules(
          AppClock.instance.now(),
          settings,
          daysAhead: 7,
        );
      }
    } catch (_) {
      // A platform delivery problem must not leave the app on its launch screen.
      // Settings reports delivery status and offers a retry.
    }
  }
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({this.auth, super.key});
  final AuthService? auth;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  int _routeVersion = 0;
  StreamSubscription<SessionEvent>? _subscription;
  late final AuthService? _auth;
  bool _recovering = false;
  String? _shownUser;

  @override
  void initState() {
    super.initState();
    _auth = widget.auth ?? BackendServices.auth;
    _shownUser = _auth?.userId;
    _subscription = _auth?.sessionEvents.listen(
      _onSession,
      onError: (Object error) {
        // Failed callbacks must not expose tokens through an uncaught stream error.
        _messenger.currentState?.showSnackBar(
          const SnackBar(
            content: Text('Could not complete sign-in. Please try again.'),
          ),
        );
      },
    );
  }

  void _replace(Widget screen) {
    final version = ++_routeVersion;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || version != _routeVersion) return;
      _navigator.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => screen),
        (_) => false,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onSession(SessionEvent event) {
    unawaited(PrayerAlarmService.instance.syncUser());
    if (event == SessionEvent.passwordRecovery) {
      _recovering = true;
      _replace(
        PasswordRecoveryScreen(
          updatePassword: true,
          controllerService: _auth,
          onPasswordSaved: () {
            _recovering = false;
            _shownUser = _auth?.userId;
            _replace(const PostLoginScreen());
          },
        ),
      );
    } else if (event == SessionEvent.signedOut) {
      _recovering = false;
      _shownUser = null;
      _replace(const IntroScreen());
    } else if (!_recovering && _auth?.userId != _shownUser) {
      _shownUser = _auth?.userId;
      _replace(const PostLoginScreen());
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      navigatorObservers: [appRouteObserver],
      scaffoldMessengerKey: _messenger,
      title: 'Prayer',
      debugShowCheckedModeBanner: false,
      theme: PrayerTheme.dark,
      home: LaunchScreen(
        nextScreen: _auth?.userId != null
            ? const PostLoginScreen()
            : const IntroScreen(),
      ),
    );
  }
}
