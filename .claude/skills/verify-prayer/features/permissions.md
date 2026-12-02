# Permissions

The app explains denied location and alarm access and offers recovery through Android settings.

## Sub-features

- PE1 covers denied, permanently denied, disabled, and timed-out location acquisition.
- PE2 covers notification denial and a successful test alarm after access is restored.
- PE3 covers exact alarms, full-screen access, overlay access, blocked channels, and resume refresh.

## How to get to it (user POV)

After the three introductory pages, and again on every launch, sign-in, and sign-out while any prayer permission is missing, `Set up Praymate` walks through location access, location services, notifications, exact alarms, full-screen alarms, display over other apps, and background battery access (`1 of 7`). Each step has `Enable` and no skip; the app continues by itself once every step is granted, including after returning from Android settings. `Set up later` and `Not now` exist only in the social blocker's setup. Retry location with Settings > `Use current location`. Settings > `Prayer reminders` offers alarm access controls, and Settings > `App permissions` lists each permission with a shortcut to Android settings. Today shows a notice with `Allow notifications`, `Allow exact alarms`, or `Review permissions` when alarms cannot ring. Today refreshes do not request location permission automatically.

## Driving it with host and Android checks

Preconditions: the host SDK or a booted development emulator for the device command.

- Run `flutter test --no-pub test/alarm_permission_flow_test.dart test/settings_screen_test.dart test/services/prayer_location_service_test.dart`. Expect each denied state and setting shortcut to behave correctly.
- The widget recipe taps `Allow notifications`, `Allow exact alarms`, `Allow full-screen alarms`, and `Allow display over other apps`. After simulated resume with granted access, require `Reminders ready.` and disappearance of the resolved action. A denied notification request must retain `Allow notifications to see prayer alarms.`. On the `App permissions` screen, `Key('setting-notifications')` identifies the Android notifications shortcut.
- Run `flutter test --no-pub test/onboarding_test.dart test/permission_setup_test.dart` for the startup gate: no skip in prayer setup, a recheck on every launch, and completion after returning from Android settings.
- Run `python tool/verify.py --android emulator-5554`. With notifications revoked, expect startup setup to stop on `Notifications` with no `Continue with Google` and no playback. After the grant and a return to the app, expect `Continue with Google` and the later test alarm to deliver.
- In that run, retain `notification-denied.png`, its XML, the denial and grant actions, and the later started-audio observation. A permission bit alone does not prove recovery.

## Gotchas

The runner changes permissions only for its newly created user, through Android's shell; the native prompt and special-access settings UIs still require manual checks. `pm revoke` kills the app, and on the next launch startup setup blocks it, so a permission cannot be denied while a screen is open. Enabling location on a new user, or the app's first location request, can bring up Google's `Location Accuracy` prompt over the app; the runner taps `No thanks`.
