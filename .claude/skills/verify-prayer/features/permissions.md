# Permissions

The app explains denied location and alarm access and offers recovery through Android settings.

## Sub-features

- PE1 covers denied, permanently denied, disabled, and timed-out location acquisition.
- PE2 covers notification denial and a successful test alarm after access is restored.
- PE3 covers exact alarms, full-screen access, overlay access, blocked channels, and resume refresh.

## How to get to it (user POV)

First launch requests permissions after the three introductory pages. Use Enable for each missing grant or Set up later to continue without granting it. Retry with Settings > Use current location. Settings > Prayer reminders offers alarm access controls and Permissions offers Android shortcuts. Today refreshes do not request location permission automatically.

## Driving it with host and Android checks

Preconditions: the host SDK or a booted development emulator for the device command.

- Run `flutter test --no-pub test/alarm_permission_flow_test.dart test/settings_screen_test.dart test/services/prayer_location_service_test.dart`. Expect each denied state and setting shortcut to behave correctly.
- The widget recipe taps `Allow notifications`, `Allow exact alarms`, `Allow full-screen alarms`, and `Allow display over other apps`. After simulated resume with granted access, require `Reminders ready.` and disappearance of the resolved action. A denied notification request must retain `Allow notifications to see prayer alarms.`. `Key('setting-notifications')` identifies the separate Android settings shortcut.
- Run `python tool/verify.py --android emulator-5554`. Expect notification denial to show an error without playback and granted access to deliver the subsequent alarm.
- In that run, retain `notification-denied.png`, its XML, the denial/retry actions, and the later started-audio observation. A permission bit alone does not prove recovery.

## Gotchas

The runner changes permissions only for its newly created user. Notification permission is changed through Android's shell; the native prompt and special-access settings UIs still require manual checks. Home does not currently display alarm-delivery permission health. Users must review Settings before relying on reminders.
