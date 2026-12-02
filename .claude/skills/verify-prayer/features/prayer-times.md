# Prayer times

The app calculates five prayers for the selected location's calendar day and keeps them available offline. Home shows them in the phone's timezone.

## Sub-features

- PT1 compares all five times with the published Adhan fixture.
- PT2 covers DST, location midnight, date-line travel, saved choices, overrides, and completed outcomes.
- PT3 rejects invalid inputs and rolls back failed location or calculation saves.

## How to get to it (user POV)

Open Today after sign-in and startup setup, which asks for location access and location services first. Open Settings to select `Use current location`, `Calculation method`, and `Asr calculation`.

Today is labelled `Home` in navigation semantics; Settings is `Settings`. The timetable heading is `Today` (`Key('home-today-heading')`).

## Driving it with Flutter tests

Preconditions: Flutter packages resolved and native SQLite available.

- Run `flutter test --no-pub test/services/prayer_schedule_service_test.dart`. Expect the reference times, local calendar boundaries, atomic failure cases, and travel journey to pass.
- Run `flutter test --no-pub test/services/prayer_location_service_test.dart test/prayer_calculation_settings_test.dart`. Expect permission recovery and settings controls to pass.
- The settings widget recipe starts with Karachi coordinates and `Asia/Karachi`, opens the Asr dropdown, selects `Hanafi`, and requires Hanafi to be selected while the Karachi method stays selected. It repeats on a small screen with enlarged text. These settings fixtures do not acquire GPS.
- For actual device proof, allow location in startup setup, set a fix with `adb -s emulator-5554 emu geo fix <longitude> <latitude>`, open Settings > `Use current location`, and require five populated prayer times and the intended timezone. Change the calculation method and Asr choice, return to Today, then relaunch offline and require the saved choices and timetable. Capture actions and both timetable views, then compare read-only stored settings and schedules. The current automated Android journey does not implement this path.

## Gotchas

GPS is replaced at the service boundary in host tests. Physical GPS acquisition, approximate location accuracy, and a local mosque timetable comparison remain device checks. The Adhan reference proves algorithm compatibility, not agreement with every local convention.

The disposable runner starts without coordinates, real schedules, or a signed-in account. Report the missing location/account precondition if attempting the real Today path. Do not inject calculation state or use a render script as its proof.
