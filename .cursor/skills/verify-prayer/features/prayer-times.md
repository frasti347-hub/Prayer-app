# Prayer times

The app calculates five prayers in the selected location's timezone and keeps them available offline.

## Sub-features

- PT1 compares all five times with the published Adhan fixture.
- PT2 covers DST, location midnight, date-line travel, saved choices, overrides, and completed outcomes.
- PT3 rejects invalid inputs and rolls back failed location or calculation saves.

## How to get to it (user POV)

Open Today after sign-in or the debug preview. Open Settings to select Use current location, calculation method, and Asr calculation.

## Driving it with Flutter tests

Preconditions: Flutter packages resolved and native SQLite available.

- Run `flutter test --no-pub test/services/prayer_schedule_service_test.dart`. Expect the reference times, local calendar boundaries, atomic failure cases, and travel journey to pass.
- Run `flutter test --no-pub test/services/prayer_location_service_test.dart test/prayer_calculation_settings_test.dart`. Expect permission recovery and settings controls to pass.

## Gotchas

GPS is replaced at the service boundary in host tests. Physical GPS acquisition, approximate location accuracy, and a local mosque timetable comparison remain device checks. The Adhan reference proves algorithm compatibility, not agreement with every local convention.
