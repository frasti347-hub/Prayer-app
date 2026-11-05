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

## First-launch permission setup

After the three introductory pages, every app launch and successful sign-in
checks current prayer access: location permission/services, notifications, exact
alarms, full-screen alarms, display over other apps, and background battery access.
Background battery access checks whether Android restricts the app's background
activity; it does not require exemption from Doze optimization. Already-allowed
background activity skips its prompt. If enabled during setup, the flow
automatically advances after Android confirms access.
Only missing access gets a prompt. Already granted access continues silently;
failed or incomplete checks offer Retry. Enable rechecks access before requesting
it, and returning from Android Settings refreshes the current step.

The introduction is saved separately and does not replay. Not now / Set up later
only defers permission setup for the current visit; old completion or skip flags
cannot suppress the next launch check. Settings also provides manual access.

The social app blocker blocks selected apps only while a prayer window is active
and that prayer is unconfirmed. Fajr ends at sunrise, leaving apps available until
Dhuhr even if Fajr was missed. Dhuhr, Asr, and Maghrib end at the next prayer's
calculated start; Isha ends at the following day's Fajr. Alarm overrides and
snoozes do not move these windows. Confirming the active prayer unlocks apps for
the remainder of its window.

The social app blocker requests Accessibility and Notification Access only when
its master switch is enabled. Both are checked before prompting and again before
activation. Cancelling or deferring setup leaves the blocker off. Existing grants
skip their prompts, and the existing disclosure precedes opening Android settings.

Home refreshes do not repeat location permission prompts.

## Local prayer schedules

The first-launch flow requests foreground location permission. GPS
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

Onboarding tests cover saved completion, interrupted permission setup, restored
sessions, and navigation through the three introduction pages. Permission setup
tests cover denial, Settings return, skipping, existing grants, read errors, and
small screens with large text. Android grant dialogs and manufacturer-specific
settings still require device verification.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## App-wide background requirement

After normal setup, all enabled scheduled functions must work when PrayerApp is closed or removed from Recents, without a daily app launch. Alarms, delay responses, offline schedule renewal, and enabled social-app blocking use durable state and Android background components rather than live screens or Dart timers. Interactive screens refresh when opened; saved location supports offline renewal without continuous background GPS. Existing explicit Retry for failed history uploads remains unchanged.

See the [background-operation contract](../docs/background-operation.md) for responsibilities, recovery, current implementation gaps, and physical-device acceptance checks. The blocker uses AccessibilityService events and a native accessibility overlay. Whenever a selected app is blocked, its supported media audio is paused as part of the same blocking action; notifications remain available. The Android implementation adds a Settings master switch, Instagram/X/Reddit choices, native blocking, and integrated supported-media pausing. See [device checks](../docs/social-blocker-testing.md) for acceptance testing and platform limitations.
