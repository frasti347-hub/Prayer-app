---
name: verify-prayer
description: Verify Prayer app's Android UI with isolated emulator journeys and host checks for schedules, alarms, permissions, saved data, authentication, history, and tab navigation. Use after changing a user flow or investigating device behavior.
---

# Verify Prayer

Read [the feature map](features/README.md) before choosing checks. Run commands from `prayer_app/`, under its `AGENTS.md`. Android is the primary app. The desktop and web folders are Flutter starter targets and cannot prove Android alarms.

## Launch

Use Flutter compatible with Dart `^3.13.1`, Python 3.10+, Java, Android SDK platform tools on PATH, and Node. This machine has Flutter 3.47.7, Dart 3.13.5, `Pixel_API_36`, and `PrayerVerify_API_36`. Set the variables in the block below first, then resolve missing packages with `flutter pub get` and `npm ci --ignore-scripts` in `supabase/tests/`. Without `FLUTTER_WINDOWS=false`, `pub get` in a fresh worktree stops at a Windows symlink error after writing `.dart_tool/package_config.json` but before generating `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`. Tests still pass, but every APK built with `--no-pub` then loads no plugins and shows `Unable to open the app. Tap to retry.` `pub get` also rewrites the tracked `macos/Flutter/GeneratedPluginRegistrant.swift`; restore it with `git checkout` before committing.

```powershell
$env:FLUTTER_WINDOWS = 'false'
$env:FLUTTER_LINUX = 'false'
$env:ANDROID_USER_HOME = Join-Path $env:USERPROFILE '.android'
adb devices -l
$verifySession = Join-Path (Get-Location) ('build/verification-session/' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ'))
New-Item -ItemType Directory -Path $verifySession -Force | Out-Null
```

If no emulator is running, start the configured AVD in a hidden window and retain its process handle:

```powershell
$verifyEmulator = Start-Process -FilePath "$env:ANDROID_SDK_ROOT/emulator/emulator.exe" -ArgumentList @('-avd', 'Pixel_API_36', '-no-snapshot-save') -WindowStyle Hidden -PassThru -RedirectStandardOutput "$verifySession/emulator.stdout.log" -RedirectStandardError "$verifySession/emulator.stderr.log"
$verifyEmulator.Id | Set-Content "$verifySession/emulator.pid"
```

Wait in bounded intervals for `adb devices -l` to show `emulator-5554 device` and `adb -s emulator-5554 shell getprop sys.boot_completed` to return `1`. Use the actual assigned serial consistently if different. Never double-launch an AVD still booting.

`Pixel_API_36` is the development emulator. Its `app.praymate` may be a release build signed with the upload key, and then the runner's debug APK fails to install with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`. Uninstalling it deletes that user's signed-in data, so run the runner on `PrayerVerify_API_36` instead: the same `google_apis` API 36 userdebug image, kept only for these journeys. Start it with the command above, replacing the AVD name. Check `pm path app.praymate` and `apksigner verify --print-certs` on the backup before replacing anything.

Use an idle development emulator exclusively. Two journeys cannot share its active user, installed APK, screen, or audio. Separate AVDs with distinct serials work with `verify.py` and `verify_doctor.py`; the older interactive helpers are fixed to `emulator-5554`. Never drive a phone with these helpers.

The runner replaces the installed APK globally while preserving existing users' app data. Back up the current configuration before replacement:

```powershell
adb -s emulator-5554 shell am get-current-user | Set-Content "$verifySession/original-user.txt"
adb -s emulator-5554 shell pm list users | Set-Content "$verifySession/original-users.txt"
$verifyPackage = @(adb -s emulator-5554 shell pm path app.praymate)
if ($verifyPackage.Count -eq 1 -and $verifyPackage[0].StartsWith('package:')) {
    adb -s emulator-5554 pull $verifyPackage[0].Substring(8).Trim() "$verifySession/original-app.apk"
    if ($LASTEXITCODE -ne 0) { throw 'APK backup failed. Stop before replacing the app.' }
    Get-FileHash "$verifySession/original-app.apk" | Format-List | Out-File "$verifySession/original-apk-hash.txt"
}
```

Stop if an existing installation uses split APKs or cannot be backed up. Then run:

```powershell
python tool/verify.py --android emulator-5554
```

This runs analysis, Flutter tests, local PostgreSQL checks, both APK builds, native instrumentation, and the UI journey. It creates an empty disposable Android user; normal app initialization creates SQLite and preferences. No `.env`, hosted credentials, signed-in account, GPS fix, or seed rows are needed for the test-alarm path. Startup setup (`Set up Praymate`) asks for every prayer permission on every launch and has no skip, so the runner grants notifications, location, exact alarms, full-screen alerts, and overlay access, and turns on location services for its user. It declines Google's `Location Accuracy` prompt whenever that covers the app. Ready means three `Next` actions, setup stopping on `Notifications` while notifications are revoked, then `Continue with Google` once they are granted, the doctor matching the installed APK, and `Alarm test tools` unlocking. Boot readiness alone is insufficient.

Cleanup below is required after success or failure. Host-only checks use `python tool/verify.py`. To prove the device feature independently after a host failure, preserve that failure, build current APKs, and run the full device journey:

```powershell
flutter build apk --debug --no-pub --android-project-arg=kotlin.incremental=false
# Continue only after exit 0.
.\android\gradlew.bat -p android :app:assembleDebugAndroidTest '-Pkotlin.incremental=false'
# Continue only after exit 0.
python tool/verify.py --android emulator-5554 --device-only
```

Retain both build logs. `--device-only` reuses APKs and records their hash. Rebuild after production changes. Never report a failed full suite as passing because the device-only command passed. The separate `.env` development launcher is `powershell -ExecutionPolicy Bypass -File .\run-android.ps1`.

## Doctor

One read-only check verifies emulator identity, completed boot, API 33+, expected current user, installed package, and exact installed-versus-local APK SHA-256:

```powershell
$verifyUser = [int](adb -s emulator-5554 shell am get-current-user)
python tool/verify_doctor.py --android emulator-5554 --user $verifyUser
```

Require exit 0 and JSON `status: PASS`. Reading the current user grants no drive ownership. For an interrupted journey, use its recorded `android.test_user` as the expected user instead. The runner calls this doctor after reaching `Continue with Google` and saves its result in `results.json`. A hash mismatch identifies a stale or differently configured build. For a restored development APK, pass `--apk "$verifySession/original-app.apk"`.

Run the doctor first whenever the instance looks wrong. Inspect `results.json`, `native.log`, and failure captures. Instrumentation must contain `native alarm integration checks passed.` without crash/failure markers. A zero shell exit alone is insufficient.

## Drive

The runner matches enabled, unambiguous Android accessibility `text` or `content-desc`, then taps bounds from the fresh accessibility tree. It drives the real debug APK, not a screenshot fixture.

The [alarm recipe](features/alarms.md) follows `Next` three times, checks that startup setup holds on `Notifications` while they are denied, grants them, then follows `Alarm test tools`, `Unlock`, and `Ring test alarm in 10 seconds`. It rings while locked, cancels `Delay` without silencing, accepts `1 min`, waits for another ring, confirms `I'm praying`, and opens `View test history`. Revoking a runtime permission kills the app, and the shell cannot block one notification channel, so the test tools' own denial message cannot be reached on a device, and no test covers it. The debug-tools password defaults to `prayer-test-2026`. The app reads it at build time (`--dart-define=PRAYER_TEST_PASSWORD=...`), and the runner types the `PRAYER_TEST_PASSWORD` shell variable, so set both or neither. It is not an account password.

The runner checks started, unmuted alarm-stream playback during both rings and stopped playback after confirmation. It copies SQLite after stopping its own user's app and requires one `Fajr / green_yellow` test response and zero real prayer instances.

Use the matching map file for other entry points. Widget tests drive real screens at existing fake authentication/GPS/platform boundaries. Native fixtures test state rules. Neither proves one continuous GPS-to-real-prayer-to-cloud journey. Missing live accounts, location, or history preconditions remain explicit gaps.

## Evidence

The runner prints `prayer_app/build/verification/<UTC timestamp>/`. Keep `results.json`, action timestamps, logs, XML, PNGs, `native.log`, and `saved-data.db`. Evidence is ignored by Git. Link the exact run directory in the handoff. The session directory above retains emulator ownership, backup, and restoration evidence outside disposable Android state.

Capture the user action and resulting state, not only a final screenshot. Verify mutations through a second read-only view, such as the copied SQLite database, and retain audio state for delivery claims. Use real controls, not internal setters or test-only endpoints. Mocks belong only at existing external-service boundaries and must be named in results.

Debug test responses must remain separate from real prayers and hosted history. Physical audibility, manufacturer restrictions, actual reboot, and hosted callbacks/uploads are not proved by an emulator. There is no dry-run flag. `--device-only` still installs APKs, switches users, rings alarms, and writes data.

## Cleanup

The runner's `finally` stops only its test user's app, restores the original active user, then stops and removes only the user it created. Require `android.cleanup: PASS`, empty `cleanup_errors`, and absence of its test user in `adb -s emulator-5554 shell pm list users`.

After interruption, read the exact run's `results.json`. Use its `android.serial`, `original_user`, and `test_user`. Restore and confirm the original user first, then force-stop the recorded test user's app, stop that user, and remove it. Never choose a user by a name prefix or remove user 0. Never remove an unrecorded user.

Restore the existing APK even after a failed run:

```powershell
if (Test-Path -LiteralPath "$verifySession/original-app.apk") {
    adb -s emulator-5554 install -r "$verifySession/original-app.apk"
    if ($LASTEXITCODE -ne 0) { throw 'Restoration failed. Retain the backup and emulator.' }
    $verifyOriginalUser = [int](Get-Content "$verifySession/original-user.txt")
    python tool/verify_doctor.py --android emulator-5554 --user $verifyOriginalUser --apk "$verifySession/original-app.apk" | Tee-Object "$verifySession/restoration-doctor.json"
    if ($LASTEXITCODE -ne 0) { throw 'Restored build or user did not match.' }
}
```

If no app was installed originally, record that the verification APK remains globally installed. Do not uninstall a package used by other users. If this run started the emulator, stop its recorded serial with `adb -s emulator-5554 emu kill` after restoring its original user. Never kill by process name or stop a pre-existing emulator.

Keep all evidence and recovery backups. After teardown, reopen the exact `results.json` and confirm its PNGs, XML, and `saved-data.db` still exist. Record host failures separately from device proof. See [proof.md](proof.md) for the executed recipe and its limits.

## Helpers

- `python tool/verify.py --help` documents the host/device runner and its automatic disposable-user cleanup.
- `python tool/verify_doctor.py --android emulator-5554 --user $verifyUser` performs the read-only identity/build check.
- `python tool/check_alarm_emulator.py --user $verifyUser --list` lists labels. A quoted label taps it; `--password` unlocks tools and `--back` navigates back. Use only a user this run created.
- `python tool/check_alarm_audio.py --user $verifyUser --seconds 30` observes an already-ringing alarm's Android playback.

Use `/maintain-verification-skill` to keep the map aligned with user flows as the app changes.
