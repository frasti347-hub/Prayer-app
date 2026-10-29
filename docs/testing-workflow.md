# Prayer app testing workflow

The audit covers prayer calculations, alarms, permissions, saved data, and authentication. The final report is in `docs/testing-audit.md`.

## Designed workflow

1. Capture the existing analysis, Flutter test, PostgreSQL policy, and Android build results.
2. Trace the five priority areas and add tests for missing behavior. Reproduce each bug before changing production code.
3. Verify each fix with the failing case and nearby tests before moving on.
4. Run native alarm integration checks and complete UI journeys in a disposable Android user.
5. Rerun the full checks. Record evidence and distinguish physical-phone and hosted-account gaps from passes.

The rigor is highest at saved-state and alarm boundaries because an incorrect save or silent alarm affects daily use. Test additions reuse existing Flutter, SQLite, native instrumentation, and Android accessibility interfaces. No new application framework is needed.

The checkpoint after each unit is a targeted passing test and an evidence file. If a check cannot run, record it as unverified. A build or a mocked platform call cannot prove device delivery.

## Data and ownership

`PrayerCalculationSettings` carries coordinates, timezone, method, and Asr choice. `PrayerScheduleService` derives location calendar dates and UTC prayer instants. `DatabaseHelper` commits settings, schedules, and instances together. Native `AlarmRuntime` owns alarm registration, ringing, and responses. `AlarmStore` retains a minimal projection for reboot before unlock. Account-tagged outcomes enter `OutcomeUploader` only for their owner.

The test runner records each check as a named command, exit code, log path, and verdict. Device journeys record accessibility labels, screenshots, native playback state, and persisted data. Only a newly created emulator user is driven. Its ID and the original user are retained for cleanup.

## Design choice

A Flutter `integration_test` entrypoint would need new authentication and GPS bootstrap seams around the existing singletons. The selected approach drives the normal debug APK through Android accessibility, reuses the native tests, and adds host journeys at existing external-service boundaries. This keeps the installed app path real and limits production changes to verified bugs.

The debug alarm journey proves test-alarm delivery and responses. Native checks prove real-prayer state rules with disposable database rows. These are complementary checks. Neither alone proves one continuous location-to-real-prayer delivery journey.

## App-wide background requirement

After normal setup, all enabled scheduled functions must work when PrayerApp is closed or removed from Recents, without a daily app launch. Alarms, delay responses, offline schedule renewal, and enabled social-app blocking use durable state and Android background components rather than live screens or Dart timers. Interactive screens refresh when opened; saved location supports offline renewal without continuous background GPS. Existing explicit Retry for failed history uploads remains unchanged.

See the [background-operation contract](background-operation.md) for responsibilities, recovery, current implementation gaps, and physical-device acceptance checks. Faster blocker detection uses AccessibilityService events and a native accessibility overlay; optional media-session control pauses supported selected-app audio while keeping notifications. This blocker/audio design is planned, not implemented by this documentation update.
