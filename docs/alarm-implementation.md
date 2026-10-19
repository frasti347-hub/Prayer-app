# Prayer alarms and test tools

The implementation is on `feature/alarm-implementation`. Android owns alarm
delivery, audio, lock-screen presentation, and responses. SQLite remains the
source for prayer schedules and outcomes. No cloud credentials are needed to ring.

## Normal use

In Settings, set the prayer location and calculation preferences, then review
**Prayer reminders** and **Permissions**. Allow notifications and exact alarms.
Full-screen alarm access allows the custom screen over the lock screen. While
the phone is in use, Android can show an actionable notification instead.

The alarm shows the app name, prayer, current time, **I'm praying**, the saved
snooze duration, and another-duration chooser. Default snooze is 10 minutes and
can be changed in Settings. Snoozing preserves the original prayer time.

Open **Alarms** in the bottom navigation or **Settings > Manage prayer alarms**.
Each namaz has an on/off switch and an editor for its snooze, Android alarm
ringtone, and a relative offset from 120 minutes before to 120 minutes after
prayer time. A ten-minute offset follows daily recalculation: 03:51 becomes
04:01, and a later day's 03:30 becomes 03:40. The original prayer schedule and
history timestamps are not shifted. The editor previews the prayer, alarm,
and Fajr sunrise times. Already-snoozed instances retain their saved due time.

The dated upcoming list reflects native registered alarms, including saved
snoozes and follow-ups. Disabled prayers are not registered, and callbacks
check the toggle again. Turning a prayer off stops its active alarm without
confirming it. Re-enabling a reminder whose due time has passed rings it now
if its delivery window is still open.

Fajr delivery ends at calculated sunrise. An initial delay that would reach
sunrise is capped at one minute before sunrise; snoozes end before sunrise.
Other prayers use the next prayer as their delivery boundary. The history rule
still finalizes an unanswered prayer when the next prayer begins. Per-prayer
preferences and the sunrise deadline are retained for Direct Boot restoration.
If a selected sound becomes unavailable, playback falls back to the default
Android alarm sound. Ringtone previews stop on leaving the picker or backgrounding
the app and time out after eight seconds. No media permission is required for
the Android alarm tones listed by [RingtoneManager](https://developer.android.com/reference/android/media/RingtoneManager).

Confirmation saves the response before attempting its account upload. It also
schedules one short, self-stopping follow-up tone 20 minutes later. Confirmed
colors describe the number of rings. A prayer becomes missed only when its next
prayer begins. Old callbacks and repeated confirmation cannot duplicate outcomes.

The app calculates a rolling week offline, renews it after alarm delivery, and
restores pending alarms on reboot, update, time changes, and permission grants.
A minimal device-protected alarm projection supports ringing before the first
unlock after reboot. Responses made there are applied to SQLite after unlocking.
Account IDs, tokens, and location are excluded from that projection.

Denied notification or exact-alarm access appears in Settings. Force-stop is an
accepted limitation: open the app again to restore its alarms. Full-screen
presentation remains subject to Android permissions and device behavior.

## Password-gated testing

Use a debug build. Open **Settings > Alarm test tools**, or **Alarm test tools**
on the sign-in introduction, so testing also works without an account.

The default test password is `prayer-test-2026`. To choose another local test
password, add `--dart-define=PRAYER_TEST_PASSWORD=your-password` to `flutter run`.
This is a development convenience gate, not an administrator account. The
navigation and mutation paths are disabled in release/profile builds, and the
native bridge checks that the installed app is debuggable.

Select a date and prayer, then either:

- Schedule a test alarm in 10 seconds. Its confirmation uses the same color
  rules and writes a test entry. Snooze and the lock-screen screen can be checked.
- Tap a response button to create or replace that prayer's test result.
- Open **View test history** to inspect the real history component using only
  those test entries. All response colors and missing entries can be tested.
- Remove the selected entry or clear all test history and cancel its alarm.

Test records live in `prayer_test_records`, separate from `prayer_instances`.
They never upload, never populate account history, and never confirm a real
prayer. An active real prayer alarm must be handled before scheduling a test.

## Failed uploads

An outcome retains its original timestamp and account ownership. A failed
request leaves `history_upload_failed` set and shows **History wasn't saved
online** with **Retry** on Today and History. Retry sends the saved record and
does not ring, reconfirm, or schedule another follow-up. No background upload
retry worker is installed. A different signed-in account cannot upload it.

## Verification

From `prayer_app`:

```powershell
flutter analyze
flutter test
flutter build apk --debug --dart-define-from-file=.env --android-project-arg=kotlin.incremental=false
```

The Kotlin flag is required on this machine because the project and Pub cache
are on different drives. No persistent Gradle configuration is changed.

Native integration checks use a disposable database and preferences:

```powershell
.\android\gradlew.bat -p android :app:assembleDebugAndroidTest '-Pkotlin.incremental=false'
adb install -r build\app\outputs\apk\androidTest\debug\app-debug-androidTest.apk
adb shell am instrument -w com.example.prayer_app.test/com.example.prayer_app.alarm.AlarmInstrumentation
```

The app's exact-alarm access must be allowed on the test device. The checks cover
stale and duplicate callbacks, saved snooze, response grades, one-time follow-up,
next-prayer cutoffs, idempotent registration, restoration, and recovery of a
response written before unlock. Use a separate Android user or emulator for
interactive testing; the UI helper in `tool/check_alarm_emulator.py` locates
controls through their observed accessibility bounds.

Before release, check physical devices for lock-screen delivery, idle mode,
reboot before first unlock, denied permissions, sound routing, and manufacturer
battery restrictions. Emulator success does not replace those checks.

### Original alarm checks on 2026-10-19

- Static analysis completed without findings, and all 125 Flutter tests passed.
- Seven native integration groups passed on the Android emulator.
- The custom alarm opened on a locked emulator after verified termination of
  the test user's app process. Snooze retained its saved timestamp, and
  confirmation appeared as a first-reminder result in separate test history.
- Debug and release APKs built. The default test password was absent from the
  release Dart AOT libraries.

### Per-prayer controls

The controls add coverage for independent toggles, offset previews and validation,
save failures, ringtone preview cleanup, small screens, landscape, large text,
and saved sunrise data. Native checks cover relative offsets following changed
prayer times, early reminders, sunrise capping and expired callbacks, canceled
disabled alarms, retained snoozes, and per-prayer sound persistence. Native tests
continue to use a disposable database and preferences rather than real history.

The completed controls passed static analysis, all 135 existing/new Flutter tests
in the full suite, and a further ringtone-selection save test added afterward.
All nine controls tests also passed together. Fourteen native integration groups
passed against the installed final debug build. The updated APK is installed on
the visible Pixel API 36 emulator. Physical-device and release-build checks remain
separate from these debug emulator results.
