# Alarms

Enabled prayer reminders ring within their delivery window and save a delay or prayer response.

## Sub-features

- AL1 checks real Android registration, stale callbacks, duplicates, cutoffs, sunrise, and reboot projection state.
- AL2 checks a locked-screen test alarm, started audio, invalid delay, saved delay, confirmation, and stopped audio.
- AL3 checks independent prayer toggles, offsets, and ringtone selection.
- AL4 opens the Alarms page's separate debug alarm preview.

## How to get to it (user POV)

Use Alarms in bottom navigation or Settings > Manage prayer alarms. `Alarm test tools`, shown only in debug builds, is available on the sign-in introduction and in Settings. The Alarms page also has a debug alarm preview.

## Driving it with the Android runner

Preconditions: a booted API 33+ development emulator and no competing session driving it.

- Launch with `python tool/verify.py --android emulator-5554`. The runner waits for an unlocked disposable user, grants every startup permission and location services, runs native checks, revokes notifications, and taps `Next` three times. It requires `Set up Praymate` to stop on `Notifications` with no way past it, grants notifications, returns to the app, and requires `Continue with Google`. It records a passing doctor with the APK hash before driving further.
- Open the introduction's `Alarm test tools`, focus the password field, enter the debug password, and tap `Unlock`. Expect `Test your prayer flow`.
- With notifications denied, startup setup blocks the app, so the runner checks denial there: no `Continue with Google`, no playback, and `notification-denied.png`. Revoking a runtime permission kills the app, so the tools' own `Could not complete this test. Check alarm permissions and try again.` message can no longer be reached on a device, and no host test asserts it. Report that message as unverified.
- After scheduling, the runner sends Home and Sleep. Require `I'm praying` on the lock screen within 35 seconds and started, unmuted alarm-stream audio. Capture `locked-alarm-ringing.png` and its XML.
- Tap `Delay`, then `Cancel`. Require `I'm praying` and continuing playback. Tap `Delay` again; the picker starts at `10 min`. Tap the row above (`9 min` down to `1 min`) to reach 1 minute and tap `Delay alarm`. Require `Delayed 1 minute` (capture `alarm-delayed.png`), playback to stop, then the alarm to ring again within 85 seconds. Capture `delayed-alarm-ringing.png` and its XML.
- Open `Delay`, choose `Cancel`, and tap `I'm praying`. Require `Logged` (capture `alarm-logged.png`) and playback to stop. Reopen the app and choose `View test history`. Require the `Test history` page (its subtitle `Local test entries only. Your account history is unchanged.`) and capture `test-history.png` and its XML.
- Require `saved-data.db` to contain exactly one `Fajr / green_yellow` test response with `confirmed_at` set and no real prayer instances. Require both the journey and cleanup to pass in `results.json`.
- For the Alarms controls and alternate entry points, run `flutter test --no-pub test/alarm_controls_test.dart test/alarm_test_tools_test.dart test/debug_alarm_card_test.dart`. Checked-in recipes tap `Change alarm time`, `10 min before`, `Set time`, `Cancel`, `Ringtone`, `Morning light`, and `Save alarm`. Expect the saved offset and ringtone, cancelled edits to retain the old value, preview playback to stop on exit, and the next alarm to reflect enabled prayers. These are widget-boundary proofs, not device delivery checks.

## Gotchas

The device journey uses debug test history. Native instrumentation uses synthetic real-prayer rows. Neither is a continuous calculated-prayer-to-upload journey. Check a physical phone for audibility, routing, DND, Doze, process death, battery restrictions, and reboot before first unlock. Force-stop requires reopening the app.

The empty test user has no location or real timetable. A real Alarms-page journey must fail with that unmet precondition until location and schedules exist. It cannot count the sign-in introduction's test alarm as coverage of Settings or the Alarms preview entry point. The chooser's title and confirm button both read `Delay alarm`. The runner taps the clickable button. `Delay` on the alarm screen opens the chooser.
