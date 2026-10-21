# Alarms

Enabled prayer reminders ring within their delivery window and save a delay or prayer response.

## Sub-features

- AL1 checks real Android registration, stale callbacks, duplicates, cutoffs, sunrise, and reboot projection state.
- AL2 checks a locked-screen test alarm, started audio, invalid delay, saved delay, confirmation, and stopped audio.
- AL3 checks independent prayer toggles, offsets, and ringtone selection.

## How to get to it (user POV)

Use Alarms in bottom navigation or Settings > Manage prayer alarms. Debug Alarm test tools is available on the sign-in introduction and in Settings. The Alarms page also has a debug alarm preview.

## Driving it with the Android runner

Preconditions: a booted API 33+ development emulator and no competing session driving it.

- Run `python tool/verify.py --android emulator-5554`. Expect the native pass summary and an overall PASS.
- Inspect `locked-alarm-ringing.png`, `delayed-alarm-ringing.png`, `test-history.png`, and `saved-data.db` in the printed evidence directory.
- Run `flutter test --no-pub test/alarm_controls_test.dart test/alarm_test_tools_test.dart test/debug_alarm_card_test.dart` for the other controls and entry points.

## Gotchas

The device journey uses debug test history. Native instrumentation uses synthetic real-prayer rows. Neither is a continuous calculated-prayer-to-upload journey. Check a physical phone for audibility, routing, DND, Doze, process death, battery restrictions, and reboot before first unlock. Force-stop requires reopening the app.
