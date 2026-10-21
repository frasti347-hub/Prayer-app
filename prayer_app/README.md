# prayer_app

A Flutter prayer reminder app for Android.

On the configured Windows development machine, start the app with:

```powershell
powershell -ExecutionPolicy Bypass -File .\run-android.ps1
```

The script uses a connected Android device, or starts the `Pixel_API_36`
emulator if none is connected. It loads Supabase settings from `.env` and
disables desktop targets only for that invocation, so Android testing does not
require Windows Developer Mode. Use `-DeviceId <id>` to select a specific device.
The launcher also disables Kotlin incremental compilation for that invocation
to avoid cache failures when the project and Pub cache are on different drives.
Reopen terminals after installing Flutter so they pick up its user PATH entry.

## Local prayer schedules

The home screen requests foreground location permission when opened. GPS
coordinates resolve to an IANA timezone offline, and `adhan_dart` calculates
today's and tomorrow's five prayer times. Both days and their prayer instances
are saved in one SQLite transaction.

In Settings, use **Use current location** to retry a denied or unavailable fix.
For permanently denied permission, enable location under **App permissions**.
Choose the calculation method and Asr calculation there too. Initial defaults
are Muslim World League and Shafi/Maliki/Hanbali. No city is assumed.

The saved location and choices survive restarts. They allow calculation without
network access or a new GPS fix. The home screen refreshes on open, every minute,
on resume, and after returning from Settings. Calendar dates and displayed times
use the location timezone. Saved instants use UTC epoch milliseconds.

Refresh preserves overrides, outcomes, and the alarm time of any prayer that
has already rung. Schema version 2 adds calculation settings without replacing
existing history. Debug artwork previews cannot affect the persisted schedule.

Android alarm delivery and background scheduling are implemented. Physical
device permission and GPS verification remains required before release.

## Accounts and cloud history

Supabase authentication, session restore, sign-out, password recovery, and cloud
heatmap reads are implemented. Email sign-up and Google OAuth use Android deep
links. The cloud schema applies per-user row-level security and prevents
duplicate outcomes for the same user, date, and prayer.

The hosted project is connected, the prayer-history migration is applied, and
the Android auth callback is configured. Anonymous history reads are denied.
See [the setup instructions](supabase/README.md) and
[deployment verification](supabase/deployment.md). Account flows still need an
Android device check. Google sign-in needs provider credentials in Supabase.

Prayer responses save locally before an immediate account upload attempt.
Failed uploads offer manual Retry. Test history stays local and never uploads.

## Verification

Run `python tool/verify.py` for analysis, Flutter tests, and local PostgreSQL
policy checks. Add `--android emulator-5554` to build and run native checks and
isolated device journeys. Evidence stays under `build/verification/`.
See [the test workflow](../docs/testing-workflow.md) and
[the audit report](../docs/testing-audit.md) for scope and remaining gaps.

Schedule tests cover calculation
reference values, permission outcomes, offline fallback, timezone/date rollover,
daylight saving, database reopen, migration, and transaction rollback.

Onboarding tests follow the intentional debug replay behavior. Release builds
use the saved completion flag.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
