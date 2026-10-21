---
name: verify-prayer
description: Run Prayer app host checks and isolated Android emulator journeys for prayer times, alarm delivery, permissions, saved data, and authentication.
---

# Verify Prayer

Read [the feature map](features/README.md) before choosing checks. Run commands from `prayer_app/`. Follow that directory's `AGENTS.md`.

## Launch

Use the installed Flutter SDK, Python 3.10 or later, Java, Android SDK, and Node. Resolve packages with `flutter pub get` and `npm install --ignore-scripts` in `supabase/tests` if missing. No `.env` is needed for these checks.

Start an available Android emulator with `flutter emulators --launch Pixel_API_36`. On Windows, start background processes with hidden windows. Wait for `adb devices -l` to report a device and `adb -s emulator-5554 shell getprop sys.boot_completed` to return `1`.

Run `python tool/verify.py --android emulator-5554`. It runs host checks, builds the app and native test APK, creates a fresh Android user, drives the normal debug APK, and cleans up. Ready means three onboarding Next actions reach Log in. The native checks precede the UI journey.

The runner installs the debug APK globally on that emulator, preserving app data. Use a development emulator. Do not run two device journeys at once. Device-only reruns use `python tool/verify.py --android emulator-5554 --device-only` and report the reused APK hash. Rebuild after production changes before claiming those changes passed.

## Doctor

Run `adb devices -l`, `flutter --version`, and `adb -s emulator-5554 shell am get-current-user`. The runner verifies `ro.kernel.qemu=1`, waits for its new user to unlock, and guards UI actions against a changed current user. It rejects phones and user 0. If the device or native process crashes, inspect the run's `results.json` and `native.log`. A shell exit code of zero alone does not mean instrumentation passed.

## Drive

Host checks use `python tool/verify.py`. Android checks add `--android emulator-5554`. The test APK has no hosted credentials. Email sign-in and recovery use the real Flutter screens with a fake authentication boundary in `test/auth_flow_test.dart`. Do not call this hosted-account verification.

The Android runner follows Next, Alarm test tools, Unlock, Ring test alarm in 10 seconds, Delay, Delay alarm, I'm praying, and View test history. It tests denied notification permission, invalid delay, a saved one-minute delay, lock-screen audio, and a persisted result. It reads a copied SQLite database to verify the result and absence of real-prayer mutations.

For scoped diagnosis, `python tool/check_alarm_emulator.py --user <owned-user-id> --list` reads the current accessibility labels. The helper requires a disposable user. Never type real account credentials through it.

## Evidence

The runner prints its unique `build/verification/<UTC timestamp>/` path. Keep `results.json`, command logs, XML snapshots, PNGs, and `saved-data.db`. Exit 0 requires every requested check and cleanup to pass. A failed prerequisite is a failure, not a skipped pass.

Drive real user controls and check their effects. Host tests may replace GPS and account network boundaries. Native fixtures are disposable state-rule tests. Debug alarm history is separate from real prayers and does not upload. These checks together do not prove one continuous GPS-to-real-prayer-to-cloud journey. Use the map's phone checks for that gap.

## Cleanup

The runner stops only its test user's app, restores the original active Android user, and removes only the user it created. Evidence remains on the host. After a host interruption, inspect `results.json` and `adb shell pm list users`. Restore the recorded original user before stopping and removing the recorded test user. Never remove a user merely because its name resembles a test user.

If this session started an emulator solely for verification, stop that emulator after restoring its original user. Do not stop an emulator another session was already using.

## Helpers

`prayer_app/tool/verify.py` owns launch, checks, isolation, UI assertions, evidence, and cleanup. `tool/check_alarm_emulator.py` is a focused accessibility helper. `tool/check_alarm_audio.py --user <id> --seconds 30` observes an already-ringing alarm's unmuted Android playback. Maintain this map with `/maintain-verification-skill` when flows change.
