# Saved data

Saved settings match the timetable, prayer responses survive restart, and failed uploads remain with their account.

## Sub-features

- SD1 checks database migrations, transaction rollback, reopen, and preservation of fired or delayed prayers.
- SD2 checks failed location and calculation saves leave both settings and schedules unchanged.
- SD3 checks account switches cannot upload another account's failed response.
- SD4 checks device test responses do not modify real prayer instances.

## How to get to it (user POV)

Change prayer settings, respond to an alarm, reopen the app, or use Retry on the upload notice. Inspect test results through Alarm test tools > View test history.

## Driving it with host and Android checks

Preconditions: resolved packages and the optional booted development emulator.

- Run `flutter test --no-pub test/data/database_helper_test.dart test/services/prayer_schedule_service_test.dart test/services/prayer_alarm_service_test.dart`. Expect all saved-state and ownership checks to pass.
- Run `python tool/verify.py --android emulator-5554`. Expect the copied database to contain exactly one second-reminder test result and zero real prayer instances.
- The device path chooses `View test history` after `I'm praying`, then stops its own app and reads a copied SQLite database. The runner requires the `Test history` page and the `prayer_test_records` row; it does not compare them, so check the visible entry against the row by hand. `confirmed_at` must be non-null, and `prayer_instances` must remain empty. Evidence is `test-history.png`, `test-history.xml`, `saved-data.db`, and `persisted_test_response` in `results.json`.
- The host ownership journey records a failed upload, changes accounts, requires the second account to be unable to retry it, switches back, and requires one successful upload with the original response timestamp. This is an external-service-boundary fixture, not a hosted upload.

## Gotchas

Calculation settings and local outcomes are device-wide. Cloud retry ownership freezes when a prayer starts and is not reassigned on account switches. Signed-out outcomes stay local. The runner does not adopt or upload them into a later account. Account-tagged cloud history is separately protected by RLS tests.
