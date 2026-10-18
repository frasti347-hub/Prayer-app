# Prayer

A Flutter app for Android that helps you keep track of the five daily prayers. It calculates prayer times on your device, shows how long remains until the next prayer, and brings your schedule together with a day and night sky above the Kaaba.

## What the app does

- Calculates Fajr, Dhuhr, Asr, Maghrib, and Isha from your location and the selected calculation method.
- Shows the next prayer, its time, and a countdown, followed by today's five-prayer schedule.
- Moves a sun along a visible path during daylight and a moon along the same path at night.
- Displays a calculated Hijri date over the Kaaba artwork and advances it at local sunset.
- Saves your location, calculation preferences, and schedules locally so prayer times remain available offline.
- Offers calculation-method and Asr choices, plus shortcuts to Android location, alarm, and permission settings.
- Supports email accounts, session restoration, password recovery, and account history through Supabase.
- Displays recorded account history in a dated prayer grid, with outcome labels and missed-prayer summaries.

## Screenshots

These are renders of the actual Flutter screens using sample data. The history shown below is illustrative, not live account data.

<table>
  <tr>
    <th>Daytime</th>
    <th>Night</th>
    <th>Prayer schedule</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/home-day.png" alt="Daytime Kaaba artwork with the sun path, next prayer countdown, and Hijri date" width="240"></td>
    <td><img src="docs/screenshots/home-night.png" alt="Nighttime Kaaba artwork with the moon path and tomorrow's next prayer" width="240"></td>
    <td><img src="docs/screenshots/prayer-schedule.png" alt="Today's five prayer times with status labels and the next prayer highlighted" width="240"></td>
  </tr>
  <tr>
    <th>Prayer history</th>
    <th>Settings</th>
    <th>Sign in</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/history.png" alt="Prayer history grid with a date column and five prayer columns" width="240"></td>
    <td><img src="docs/screenshots/settings.png" alt="Location, prayer calculation, and Android settings controls" width="240"></td>
    <td><img src="docs/screenshots/sign-in.png" alt="Email and password sign-in form" width="240"></td>
  </tr>
</table>

## How prayer times work

The app uses `adhan_dart` to calculate prayer times locally from coordinates, the date, and calculation settings. It does not need the Aladhan API. Coordinates are mapped to a timezone offline, and the app stores today's and tomorrow's schedules in SQLite.

The initial calculation method is Muslim World League, with the Shafi/Maliki/Hanbali Asr calculation. Both are adjustable in Settings. Use the method and Asr setting that match your local timetable.

Sunrise and sunset use the saved location. The moon's path is a visual indication of progress through the night, rather than an astronomical moon-position prediction. The Hijri date uses an offline tabular calendar; local moon-sighting dates may differ.

## Current development status

Prayer-time calculation, local persistence, the redesigned interface, and account/history integration are implemented. Android location has been checked in the emulator.

The following work remains:

- Background alarm delivery, repeating reminders, and the full-screen prayer response flow.
- Connecting prayer-response handlers to local outcomes and cloud uploads, including manual upload recovery.
- Configuring the Google sign-in provider before its sign-in option can be used.
- Completing physical Android device checks for location, account callbacks, session restoration, and password recovery.

The app is under development. The presence of an alarm or permission setting does not mean background alarms are already implemented.

## Run locally

You need a Flutter SDK compatible with Dart `^3.13.1`, the Android SDK, and an Android emulator or device.

1. Open the Flutter project:

   ```bash
   cd prayer_app
   flutter pub get
   ```

2. Copy `.env.example` to `.env` and fill in your Supabase URL and publishable key. Follow the [Supabase setup guide](prayer_app/supabase/README.md) for the database and authentication configuration. The `.env` file is ignored by Git.

3. Start an emulator or connect a device, then run:

   ```bash
   flutter devices
   flutter run -d emulator-5554 --dart-define-from-file=.env
   ```

   Replace `emulator-5554` with the Android device ID shown by `flutter devices`. Allow location access when prompted. For an emulator, set its simulated coordinates to the city you want to test.

Debug builds replay onboarding so the opening screens can be reviewed. Release builds use the saved onboarding-completion flag.

## Development and verification

From `prayer_app/`:

```bash
flutter analyze
flutter test
```

The tests cover prayer calculation, location permissions and timeouts, local storage, timezone and date changes, Hijri conversion, sun/moon progress, account flows, history loading, and responsive layouts with enlarged text and reduced motion.

To render fresh UI previews:

```bash
flutter test --no-pub tool/render_home_preview.dart tool/render_ui_rehaul.dart
```

The preview scripts use isolated fixtures and write images under `prayer_app/build/`. They do not add sample records to an app database or a hosted account.

## Project notes

- [Design guidelines](prayer_app/design-guidelines.md)
- [Technical specification](prayer_app/prayer-app-spec.md)
- [Android device verification checklist](docs/prayer-schedule-device-check.md)
- [Supabase setup](prayer_app/supabase/README.md)
- [Third-party notices](prayer_app/THIRD_PARTY_NOTICES.md)
