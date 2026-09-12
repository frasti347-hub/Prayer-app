# Local Prayer Database Implementation Plan

**Goal:** Build the Dart SQLite foundation requested in `prayer-app-spec.md`.

**Architecture:** `lib/data/database_helper.dart` owns opening, versioned schema creation, and transactional schedule/instance persistence. Shared prayer/status/bucket enums live in `lib/data/prayer_values.dart`. Android uses sqflite; automated tests inject a real SQLite FFI factory.

**Scope:** Local tables and persistence only. Alarm delivery, UI, auth, and Supabase remain subsequent phases. Follow `coding-guidelines.md`; no merge before real-device testing.

- [x] Add sqflite/path and the development-only SQLite test driver.
- [x] Write tests in `prayer_app/test/data/database_helper_test.dart` for schema constraints, duplicate prevention, schedule refresh/override guards, and persistence across reopen. Run `flutter test test/data/database_helper_test.dart` before implementation to establish missing functionality.
- [x] Implement version 1 with foreign keys, unique daily prayer keys, enum/check constraints, saved next alarm times and failed-upload markers. Store timestamps as UTC epoch milliseconds and calendar dates as validated YYYY-MM-DD text.
- [x] Add transactional `upsertPrayerSchedule`, `createPrayerInstances`, `setOverride`, and date-filtered reads. Preserve overrides and instance IDs on refresh. Only pending instances with zero rings can be rescheduled.
- [x] Run the full Flutter test suite, formatting and analysis; inspect changes against the spec. Record any device-testing limitation without merging.

Validation: 12 SQLite persistence tests plus the existing widget test pass. Static analysis and formatting checks pass. Independent code review found no correctness issues within scope. No Android device is connected; device verification remains required before merging. Changes remain uncommitted on `codex/local-prayer-database`.
