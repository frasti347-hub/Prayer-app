import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'screens/launch_screen.dart';
import 'screens/permission_setup_screen.dart';
import 'screens/intro_screen.dart';
import 'screens/post_login_screen.dart';
import 'screens/password_recovery_screen.dart';
import 'config/home_artwork_settings.dart';
import 'config/supabase_config.dart';
import 'services/auth_service.dart';
import 'services/backend_services.dart';
import 'theme/prayer_theme.dart';
import 'data/database_helper.dart';
import 'services/alarm_background.dart';
import 'services/app_clock.dart';
import 'services/app_route_observer.dart';
import 'services/perf_trace.dart';
import 'services/prayer_alarm_service.dart';
import 'services/prayer_schedule_service.dart';
import 'services/saved_outcomes.dart';
import 'state/home_controller.dart';
import 'state/page_artwork.dart';

@pragma('vm:entry-point')
Future<void> alarmBackgroundMain() => runAlarmBackground();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PerfTrace.mark('main_start');
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['timezone_finder boundary data'],
      'Time zone boundary data © OpenStreetMap contributors, available under '
      'the Open Database License (ODbL). Boundaries built by Timezone Boundary Builder.\n'
      'https://www.openstreetmap.org/copyright\n'
      'https://opendatacommons.org/licenses/odbl/1-0/\n'
      'https://github.com/evansiroky/timezone-boundary-builder',
    );
    for (final font in ['Outfit', 'Fraunces', 'ElMessiri']) {
      yield LicenseEntryWithLineBreaks([
        '$font font',
      ], await rootBundle.loadString('assets/fonts/OFL-$font.txt'));
    }
  });
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: PrayerColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  // Everything the first screen needs is read together, so the first frame is
  // already Home with its saved prayer times and artwork.
  final home = HomeController(
    scheduleService: PrayerScheduleService.instance,
    loadAlarmPreferences: PrayerAlarmService.instance.preferences,
    loadAlarmStatus: PrayerAlarmService.instance.status,
  );
  final backend = BackendServices.initialize(SupabaseConfig.fromEnvironment)
      .whenComplete(() => PerfTrace.mark('backend_ready'));
  bool? onboarded;
  var permissionsGranted = false;
  await Future.wait([
    backend,
    home
        .loadSaved()
        .then((_) => _decodeArtwork(home))
        .whenComplete(() => PerfTrace.mark('home_loaded')),
    LaunchScreen.loadCompletion()
        .then<void>((value) => onboarded = value, onError: (Object _) {})
        .whenComplete(() => PerfTrace.mark('onboarding_read')),
    if (PrayerAlarmService.supported)
      PermissionGate.prayerAccessGranted()
          .then((value) => permissionsGranted = value)
          .whenComplete(() => PerfTrace.mark('permissions_read')),
  ]).timeout(const Duration(seconds: 2), onTimeout: () => const []);
  // Setup and the other pages show the same artwork as Home.
  PageArtwork.current.value = HomeArtworkSettings.selectAsset(
    home.artwork.asset,
  );
  // Signing in or out must not wait on the rest, only the first frame does.
  await backend;
  // Home read its rows before the backend knew who is signed in.
  home.applyAccount();
  Future<void>? alarmReady;
  if (PrayerAlarmService.supported) {
    final alarms = PrayerAlarmService.instance;
    final ready = Completer<void>();
    alarmReady = ready.future;
    PrayerScheduleService.instance.beforeScheduleChange = () async {
      await ready.future;
      await alarms.flush();
    };
    PrayerScheduleService.instance.onSchedulesChanged = () async {
      // New rows start unanswered. The account's saved outcomes go on them
      // before the alarm engine can expire them as missed.
      await SavedOutcomes.instance.restore(AppClock.instance.now());
      await alarms.reconcile();
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(() async {
        try {
          await DatabaseHelper.instance.database;
          await alarms.syncUser();
          await alarms.flush();
        } catch (_) {
          // Saved rows remain available when the platform bridge fails.
        } finally {
          ready.complete();
        }
        try {
          await PrayerScheduleService.instance.refresh(AppClock.instance.now());
        } catch (_) {
          // Settings exposes platform delivery failures and retry controls.
        }
      }());
    });
  }
  PerfTrace.mark('run_app');
  runApp(
    MyApp(
      alarmReady: alarmReady,
      home: home,
      onboarded: onboarded,
      permissionsGranted: permissionsGranted,
    ),
  );
}

/// Decodes the artwork Home is about to show, so it is in the first frame.
Future<void> _decodeArtwork(HomeController home) {
  final done = Completer<void>();
  final stream = AssetImage(HomeArtworkSettings.selectAsset(home.artwork.asset))
      .resolve(ImageConfiguration(bundle: rootBundle));
  late final ImageStreamListener listener;
  void finish() {
    stream.removeListener(listener);
    if (!done.isCompleted) done.complete();
  }

  listener = ImageStreamListener(
    (_, _) => finish(),
    onError: (_, _) => finish(),
  );
  stream.addListener(listener);
  return done.future;
}

class MyApp extends StatefulWidget {
  const MyApp({
    this.auth,
    this.alarmReady,
    this.home,
    this.onboarded,
    this.permissionsGranted = false,
    super.key,
  });
  final Future<void>? alarmReady;
  final AuthService? auth;

  /// Startup reads made before the first frame. The first Home uses [home].
  final HomeController? home;
  final bool? onboarded;
  final bool permissionsGranted;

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

  /// Android calls this when a home screen widget is tapped.
  static const _widgets = MethodChannel('prayer_app/widgets');

  @override
  void initState() {
    super.initState();
    _auth = widget.auth ?? BackendServices.auth;
    _shownUser = _auth?.userId;
    _widgets.setMethodCallHandler((call) async {
      // Today is at the bottom only once signed in. Signed out, the pages above
      // it can hold a half-filled form.
      if (call.method != 'openToday' || _shownUser == null || _recovering) {
        return;
      }
      _navigator.currentState?.popUntil((route) => route.isFirst);
    });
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
    BackendServices.historyPages?.sessionChanged();
    unawaited(() async {
      await widget.alarmReady;
      await PrayerAlarmService.instance.syncUser();
    }());
    if (event == SessionEvent.passwordRecovery) {
      _recovering = true;
      _replace(
        PasswordRecoveryScreen(
          updatePassword: true,
          controllerService: _auth,
          onPasswordSaved: () {
            _recovering = false;
            _shownUser = _auth?.userId;
            _replace(const PermissionGate(child: PostLoginScreen()));
          },
        ),
      );
    } else if (event == SessionEvent.signedOut) {
      _recovering = false;
      _shownUser = null;
      _replace(const PermissionGate(child: IntroScreen()));
    } else if (!_recovering && _auth?.userId != _shownUser) {
      _shownUser = _auth?.userId;
      _replace(const PermissionGate(child: PostLoginScreen()));
    }
  }

  @override
  void dispose() {
    _widgets.setMethodCallHandler(null);
    _subscription?.cancel();
    widget.home?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigator,
      navigatorObservers: [appRouteObserver],
      scaffoldMessengerKey: _messenger,
      title: 'Praymate',
      debugShowCheckedModeBanner: false,
      theme: PrayerTheme.dark,
      home: LaunchScreen(
        completed: widget.onboarded,
        permissionsGranted: widget.permissionsGranted,
        nextScreen: _auth?.userId != null
            ? PostLoginScreen(controller: widget.home)
            : const IntroScreen(),
      ),
    );
  }
}
