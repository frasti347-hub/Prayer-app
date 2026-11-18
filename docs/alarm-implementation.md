# Prayer alarms and test tools

Android owns alarm delivery, audio, lock-screen presentation, and responses.
SQLite remains the source for prayer schedules and outcomes. No cloud
credentials are needed to ring.

## Normal use

In Settings, set the prayer location and calculation preferences, then review
**Prayer reminders** and **Permissions**. Allow notifications and exact alarms.
Full-screen alarm access allows the custom screen over the lock screen. While
the phone is in use, **Display over other apps** access lets the alarm activity
open over another app. Without it, Android can show an actionable notification.

The ringing screen shows **It's time to pray**, the prayer name, **I'm praying**,
and **Delay**. There is no dismiss or stop button. System Back does not close
the ringing screen, and the sound has no fixed one-minute timeout.

Tapping **I'm praying** shrinks the button to **Logging** with a spinner and
fades **Delay** out. Once the response is saved, the button turns to
**Logged** with a tick, **<prayer> logged at <time>.** fades in, and the
screen closes about two seconds later. If saving fails, the buttons come back.

**Delay** crossfades the screen into **Delay alarm**, a scrolling 1 to 120
minute picker that starts at 10 minutes (or fewer when the prayer's window
closes sooner). A live line under it reads **<prayer> rings again at <time>**.
**Delay alarm** schedules the next reminder for the confirmation time plus the
selected number of minutes, then shows a clock and **Delayed N minutes**
before the screen closes. The reminder must fall before the prayer's delivery
window ends. Until the reminder is successfully scheduled and saved, the alarm
keeps ringing; a failed save returns to the picker with the error.

**Cancel** returns to the ringing screen without changing the prayer, stopping
the sound, or scheduling a reminder. System Back does not close the picker.
The notification's **Delay** action opens the same picker.

Swiping the ringing notification away stops the sound and rings again five
minutes later. If five minutes would pass the end of the delivery window, the
reminder rings 30 seconds before the window ends instead. A swipe in the last
30 seconds keeps the notification. A swipe counts as one accepted delay, so it
lowers the history color the same way a chosen delay does.

Each delayed reminder rings with the same controls, and the user can delay
again until the delivery window ends or they tap **I'm praying**. Each accepted
delay increments `delay_count` once; returning with **Back**, invalid choices,
and duplicate responses do not increment it. There is no saved/default snooze
duration or quick fixed-delay action.

Open **Alarms** in the bottom navigation or **Settings > Manage prayer alarms**.
Each namaz has an on/off switch and an editor for its Android alarm ringtone
and **Change alarm time** control. Choosing an hour/minute stores the difference
from the calculated prayer time as a relative offset, from 120 minutes before
to 120 minutes after prayer time. A ten-minute offset follows daily
recalculation: 03:51 becomes 04:01, and a later day's 03:30 becomes 03:40.
The original prayer schedule and
history timestamps are not shifted. The editor previews the prayer, alarm,
and Fajr sunrise times. Already-delayed instances retain their saved reminder
time when the custom offset changes.

The home screen's **Next prayer** and **Today's prayers** show the configured
prayer alarm time, including its custom offset. A one-off delay does not replace
that displayed time: delaying Isha to 22:40 schedules a reminder without changing
Isha's configured time on Home. The alarms screen's next alarm and each prayer's
next ring time reflect native due times, including chosen reminders.

Disabled prayers are not registered, and callbacks check the toggle again.
Disabling a prayer is blocked while its alarm is ringing or waiting for a
chosen reminder. Re-enabling a reminder whose due time has passed rings it now
if its delivery window is still open.

A prayer that passes while its switch is off and that never rang is saved as
**alarm off**, not missed. Home shows **Alarm not set** for it and History
shows a neutral blue cell. Tapping that cell asks **Did you pray?** with
**Prayed** and **Missed**. Prayed is saved as a teal self-reported result with
no confirmation time, and Missed is saved as red. The answer is sent online
first and only then saved on the phone. A prayer whose alarm was blocked by a
missing permission still counts as missed.

Fajr delivery ends at calculated sunrise. An initial custom offset that would
reach sunrise is capped at one minute before sunrise; chosen reminders must
also fall before sunrise. Other prayers use the next prayer as their delivery
boundary. The history rule
still finalizes an unanswered prayer when the next prayer begins. Per-prayer
preferences and the sunrise deadline are retained for Direct Boot restoration.
If a selected sound becomes unavailable, playback falls back to the default
Android alarm sound, then to a built-in backup tone if the default also fails.
The foreground audio service loops the alarm, holds a wake lock while active,
and checks playback every two seconds to resume or recreate an interrupted
player. Audio-focus changes do not intentionally pause or duck the alarm;
Android still controls final audio routing and system restrictions.
Ringtone previews stop on leaving the picker or backgrounding the app and time
out after eight seconds. No media permission is required for
the Android alarm tones listed by [RingtoneManager](https://developer.android.com/reference/android/media/RingtoneManager).

**I'm praying** saves the response, stops the alarm, and completes the reminder
chain before attempting its account upload. It does not schedule a follow-up
tone. Confirmed history colors depend on accepted delays: zero is bright green,
one is green-yellow, two is yellow-green, and three or more is yellow. A prayer
becomes missed/red when the next prayer begins. Old callbacks and repeated
confirmation cannot duplicate outcomes.

The app calculates a rolling week offline, renews it after alarm delivery, and
restores pending alarms on reboot, update, time changes, and permission grants.
A minimal device-protected alarm projection supports ringing before the first
unlock after reboot. Responses made there are applied to SQLite after unlocking.
Account IDs, tokens, and location are excluded from that projection.

Denied notification or exact-alarm access appears in Settings. After a force
stop, the next reconciliation registers any alarm Android dropped. If Android
refuses to start the alarm service when an alarm fires, the alarm is registered
again after 30 seconds, doubling up to five minutes, for up to ten attempts. Full-screen
presentation remains subject to Android permissions and device behavior.
Unexpected process death remains a recovery risk: the audio service returns
`START_NOT_STICKY`, so restoration of saved ringing state depends on a later
reconciliation event rather than an automatic service restart. Playback-monitor
recovery applies while the process is still alive.

## Temporary sixth alarm

Android debug builds show a **Test alarm** card below the five prayers in
**Alarms**. This is a temporary development feature, not a sixth real prayer,
and is absent from release/profile UI.

- **Set time** schedules the next occurrence of the selected device-clock time,
  today or tomorrow. It is unavailable while a test reminder chain is active.
- **Ring now** starts a fresh test in about one second and can be used repeatedly,
  including while an earlier test is ringing or delayed. It replaces that test
  session and resets its counters. It cannot interrupt an active real prayer alarm.
- The test uses the same ringing screen, minutes picker, **Back**, and
  **I'm praying** flow. Its reminders use the same delay counter.

This standalone test never changes real prayer times or writes prayer/test
history. Old test-session deliveries and responses are rejected after a restart.
It shares the native test-alarm slot with the password-gated tools below.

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
  rules and writes a test entry. Repeated delays and the lock-screen screen
  can be checked.
- Tap a response button to create or replace that prayer's test result.
- Open **View test history** to inspect the real history component using only
  those test entries. All response colors and missing entries can be tested.
- Remove the selected entry or clear all test history. Clearing/canceling an
  active test reminder chain is blocked; use the ringing screen to respond.

Test records live in `prayer_test_records`, separate from `prayer_instances`.
They never upload, never populate account history, and never confirm a real
prayer. An active real prayer alarm must be handled before scheduling a test.

## Failed uploads

An outcome retains its original timestamp and account ownership. A failed
request leaves `history_upload_failed` set and shows **History wasn't saved
online** with **Retry** on Today and History. Retry sends the saved record and
does not ring, reconfirm, or schedule another alarm. No background upload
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

Native integration checks use a disposable database and preferences. Run them
in a separate test emulator or a disposable Android user, because they also
exercise native alarm registration and audio. For an already-created, started,
and unlocked disposable user with the app installed:

```powershell
.\android\gradlew.bat -p android :app:assembleDebugAndroidTest '-Pkotlin.incremental=false'
adb install -r build\app\outputs\apk\androidTest\debug\app-debug-androidTest.apk
$alarmTestUser = 15 # Replace with your disposable user's ID.
adb shell cmd package install-existing --user $alarmTestUser com.example.prayer_app.test
adb shell am instrument --user $alarmTestUser -w com.example.prayer_app.test/com.example.prayer_app.alarm.AlarmInstrumentation
```

The app's notifications and exact-alarm access must be allowed in that test user.
The checks cover stale and duplicate callbacks, saved minute-based reminders,
delay counters and response colors, absence of post-confirmation follow-ups,
next-prayer cutoffs, idempotent registration, restoration, recovery of a response
written before unlock, repeated standalone test restarts, old-session rejection,
and audio recovery. The UI helper in `tool/check_alarm_emulator.py` locates
controls through their observed accessibility bounds.

### Repeating-alarm verification on 2026-10-20

- All 179 Flutter tests passed, and static analysis reported no issues.
- All 29 native integration groups passed with the audio-recovery observation
  window increased from six to fifteen seconds. The shorter window had failed
  while Android was still recovering the media player.
- A remaining test-harness weakness was identified: the audio test assumes a
  `MediaPlayer` exists before forcing a pause/reset. If playback has fallen back
  to `ToneGenerator`, that cast can crash the test even though the backup is
  playing. A passing run does not remove this limitation.
- Automatic recovery after unexpected process death was identified as a code
  review risk; that interruption case was not reproduced in this verification.

Before release, check physical devices for lock-screen delivery, idle mode,
reboot before first unlock, denied permissions, sound routing, and manufacturer
battery restrictions. Emulator success does not replace those checks.

### Historical checks: original alarms on 2026-10-19

The results below describe earlier implementations and are retained as history;
references to snooze and earlier test counts are specific to those checkpoints.

- Static analysis completed without findings, and all 125 Flutter tests passed.
- Seven native integration groups passed on the Android emulator.
- The custom alarm opened on a locked emulator after verified termination of
  the test user's app process. Snooze retained its saved timestamp, and
  confirmation appeared as a first-reminder result in separate test history.
- Debug and release APKs built. The default test password was absent from the
  release Dart AOT libraries.

### Historical checks: per-prayer controls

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

## App-wide background requirement

After normal setup, all enabled scheduled functions must work when PrayerApp is closed or removed from Recents, without a daily app launch. Alarms, delay responses, offline schedule renewal, and enabled social-app blocking use durable state and Android background components rather than live screens or Dart timers. Interactive screens refresh when opened; saved location supports offline renewal without continuous background GPS. Existing explicit Retry for failed history uploads remains unchanged.

See the [background-operation contract](background-operation.md) for responsibilities, recovery, current implementation gaps, and physical-device acceptance checks. Faster blocker detection uses AccessibilityService events and a native accessibility overlay; optional media-session control pauses supported selected-app audio while keeping notifications. This blocker/audio design is planned, not implemented by this documentation update.
