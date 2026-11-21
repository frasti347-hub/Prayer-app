# Prayer

A Flutter app for Android that helps you keep track of the five daily prayers. It calculates prayer times on your device, shows how long remains until the next prayer, and brings your schedule together with a day and night sky above the Kaaba.

## What the app does

- Calculates Fajr, Dhuhr, Asr, Maghrib, and Isha from your location and the selected calculation method.
- Shows the next prayer, its time, and a countdown, followed by today's five-prayer schedule.
- Moves a sun along a visible path during daylight and a moon along the same path at night.
- Displays a calculated Hijri date over the Kaaba artwork and advances it at local sunset.
- Saves your location, calculation preferences, and schedules locally so prayer times remain available offline.
- Offers calculation-method and Asr choices, plus shortcuts to Android location, alarm, and permission settings.
- Schedules Android prayer alarms with a separate on/off switch, timing offset, and ringtone for each prayer.
- Opens a prayer response screen with "I'm praying" and a delay chooser, and saves outcomes locally before uploading them to the signed-in account.
- Supports email accounts, session restoration, password recovery, and account history through Supabase.
- Displays recorded account history in a dated prayer grid, with outcome labels and missed-prayer summaries.

## Screenshots

The Google Play listing screenshots, updated 19 November 2026. The source files are in `docs/store/screenshots/`.

<table>
  <tr>
    <th>Home</th>
    <th>Prayer alarm</th>
    <th>Social app blocker</th>
  </tr>
  <tr>
    <td><img src="docs/store/screenshots/1-home.png" alt="Home screen under the caption Pray on time, every time, with the Dhuhr countdown, sun arc over the Kaaba, and today's prayer list" width="240"></td>
    <td><img src="docs/store/screenshots/2-alarm.png" alt="Fajr alarm screen under the caption An alarm that waits for you, with I'm praying and Delay buttons" width="240"></td>
    <td><img src="docs/store/screenshots/3-blocker.png" alt="Social app blocker under the caption Pause social apps at prayer time, with switches for Instagram, X, Reddit, Facebook, and TikTok" width="240"></td>
  </tr>
  <tr>
    <th>Alarms</th>
    <th>History</th>
  </tr>
  <tr>
    <td><img src="docs/store/screenshots/4-alarms.png" alt="Alarms screen under the caption An alarm for each prayer, with the next Fajr alarm and the daily alarm list" width="240"></td>
    <td><img src="docs/store/screenshots/5-history.png" alt="History grid under the caption See every prayer you kept, with a month of prayers colored by outcome" width="240"></td>
  </tr>
</table>

### More screens

Fresh renders from the app on `main`, updated 11 November 2026, showing the Outfit and Fraunces typography, the Home sky arc, and the time-adaptive Kaaba artwork across every page. These use the actual Flutter screens with sample schedules, history, device permissions, and ringtone names, not live account data.

<table>
  <tr>
    <th>Onboarding 1 of 3</th>
    <th>Onboarding 2 of 3</th>
    <th>Onboarding 3 of 3</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/onboarding-1.png" alt="First onboarding screen with daytime Kaaba artwork in an arch and an introduction to daily prayer" width="240"></td>
    <td><img src="docs/screenshots/onboarding-2.png" alt="Second onboarding screen with evening Kaaba artwork and a message about prayer reminders" width="240"></td>
    <td><img src="docs/screenshots/onboarding-3.png" alt="Third onboarding screen with nighttime Kaaba artwork and an introduction to the app as a prayer reminder" width="240"></td>
  </tr>
  <tr>
    <th>Daytime</th>
    <th>Night</th>
    <th>Prayer schedule</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/home-day.png" alt="Daytime Home screen with the next prayer countdown, Hijri date, sun arc over the Kaaba, and today's prayer list" width="240"></td>
    <td><img src="docs/screenshots/home-night.png" alt="Nighttime Home screen with the moon arc over the Kaaba, tomorrow's Fajr countdown, and completed prayers" width="240"></td>
    <td><img src="docs/screenshots/prayer-schedule.png" alt="Evening Home screen with all five prayer times, status labels, and Maghrib highlighted as next" width="240"></td>
  </tr>
  <tr>
    <th>Prayer history</th>
    <th>Settings</th>
    <th>Sign in</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/history.png" alt="Prayer history grid under evening Kaaba artwork, with a date column, five prayer columns, and an outcome legend" width="240"></td>
    <td><img src="docs/screenshots/settings.png" alt="Settings with location, calculation method, Asr calculation, and prayer reminder controls" width="240"></td>
    <td><img src="docs/screenshots/sign-in.png" alt="Welcome back sign-in form with email, password, and Continue with Google" width="240"></td>
  </tr>
  <tr>
    <th>Prayer alarms</th>
    <th>Alarm editor</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/alarms.png" alt="Next scheduled alarm highlighted above the daily prayer alarm cards" width="240"></td>
    <td><img src="docs/screenshots/alarm-editor.png" alt="Fajr alarm editor with enabled switch, timing preview, sunrise guidance, and save button" width="240"></td>
  </tr>
  <tr>
    <th>Daily alarm controls</th>
    <th>Alarm time picker</th>
    <th>Alarm ringtone</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/daily-alarms.png" alt="Asr, Maghrib, and Isha alarm cards with individual switches and ring times" width="240"></td>
    <td><img src="docs/screenshots/alarm-time-picker.png" alt="Alarm time sheet with timing shortcuts, hour and minute wheels, and persistent action buttons" width="240"></td>
    <td><img src="docs/screenshots/alarm-ringtone.png" alt="Ringtone picker with the selected alarm sound and buttons to preview each sound" width="240"></td>
  </tr>
</table>

## How prayer times work

The app uses `adhan_dart` to calculate prayer times locally from coordinates, the date, and calculation settings. It does not need the Aladhan API. Coordinates are mapped to a timezone offline, and the app stores today's and tomorrow's schedules in SQLite.

The initial calculation method is Muslim World League, with the Shafi/Maliki/Hanbali Asr calculation. Both are adjustable in Settings. Use the method and Asr setting that match your local timetable.

Sunrise and sunset use the saved location. The moon's path is a visual indication of progress through the night, rather than an astronomical moon-position prediction. The Hijri date uses an offline tabular calendar; local moon-sighting dates may differ.

## Current development status

Prayer-time calculation, local persistence, the redesigned interface, and account/history integration are implemented. Android alarms include a rolling week of schedules, per-prayer controls, lock-screen responses, chosen delays, and restoration after reboot. Outcomes save locally before upload, with a Retry action for failed history uploads. Android location and alarm flows have been checked in the emulator.

The following work remains:

- Configuring the Google sign-in provider before its sign-in option can be used.
- Completing physical Android device checks for alarm delivery and permissions, location, account callbacks, session restoration, and password recovery.

The app is under development. Alarm delivery depends on Android permissions and device behavior. After force-stopping the app, open it again to restore alarms.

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

Run the repeatable host checks with `python tool/verify.py`. For an available
Android emulator, use `python tool/verify.py --android emulator-5554`. This also
builds the APKs and runs native and UI journeys in a disposable Android user.
Logs, screenshots, and persisted-data evidence stay in `build/verification/`.
See the [testing workflow](docs/testing-workflow.md),
[audit report](docs/testing-audit.md), and
[verification feature map](.claude/skills/verify-prayer/features/README.md).

To render fresh UI previews:

```bash
flutter test --no-pub tool/render_home_preview.dart tool/render_ui_rehaul.dart
```

The preview scripts use isolated fixtures and write images under `prayer_app/build/`. They do not add sample records to an app database or a hosted account. The alarm renders include the overview, daily controls, editor, time picker, and ringtone picker. Copy the onboarding, day/night home, schedule, history, settings, sign-in, and alarm renders into `docs/screenshots/` to refresh this gallery.

### Claude Code setup

`.mcp.json` adds two MCP servers. `dart` runs `dart mcp-server` from your Dart SDK and needs no setup. `supabase` connects read only to the hosted project. Set a user environment variable named `SUPABASE_PROJECT_REF` to the subdomain in your `SUPABASE_URL` (the part before `.supabase.co`), restart Claude Code, approve both servers, and sign in to Supabase through `/mcp`. No keys or tokens are stored in the repository.

The `.claude/agents/` folder holds `security-reviewer`, `native-alarm-reviewer` and `log-reader`. The `verify-prayer` skill lives in `.claude/skills/verify-prayer/`.

## Project notes

- [Design guidelines](prayer_app/design-guidelines.md)
- [Technical specification](prayer_app/prayer-app-spec.md)
- [Android device verification checklist](docs/prayer-schedule-device-check.md)
- [Supabase setup](prayer_app/supabase/README.md)
- [Third-party notices](prayer_app/THIRD_PARTY_NOTICES.md)

## App-wide background requirement

After normal setup, all enabled scheduled functions must work when PrayerApp is closed or removed from Recents, without a daily app launch. Alarms, delay responses, offline schedule renewal, and enabled social-app blocking use durable state and Android background components rather than live screens or Dart timers. Interactive screens refresh when opened; saved location supports offline renewal without continuous background GPS. Existing explicit Retry for failed history uploads remains unchanged.

See the [background-operation contract](docs/background-operation.md) for responsibilities, recovery, current implementation gaps, and physical-device acceptance checks. Faster blocker detection uses AccessibilityService events and a native accessibility overlay; optional media-session control pauses supported selected-app audio while keeping notifications. Both are implemented in `PrayerAccessibilityService` and `PrayerMediaListener`, and the blocker only enforces while an account is signed in.
