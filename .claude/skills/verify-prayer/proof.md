# Executed verification proof

On 2 December 2026, a maintenance pass ran the skill on Windows with Flutter 3.47.7 and Dart 3.13.5 against `PrayerVerify_API_36`, a `google_apis` API 36 userdebug emulator kept for runner journeys. This is Android emulator proof, not a physical-device or hosted-account run.

## Why a separate emulator

`Pixel_API_36` holds a release build signed with the upload key and signed in to an account, so the runner's debug APK failed with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`. `PlayStore_API_36` holds a split-APK install, which the skill stops on. `Pixel_10_Pro` does not boot because its system image lacks `kernel-ranchu`. `PrayerVerify_API_36` was created with `avdmanager` from `system-images;android-36;google_apis;x86_64` on the `pixel_6` profile (1080x2400).

## Full run before the fix

`python tool/verify.py --android emulator-5554` passed analysis, all 377 Flutter tests, 26 PostgreSQL policy and constraint checks, both APK builds, native alarm instrumentation, and social blocker checks. The journey then failed with `Expected one visible 'Set up later': 0 matching controls`, because commit a499f6e made startup setup require every prayer permission with no skip. Evidence: `prayer_app/build/verification/20261201T191305388871Z/` (`failure.png` shows `Set up Praymate`, `1 of 7`, `Location access`). Cleanup passed.

## Device run after the fix

The runner now grants location and turns on location services, declines Google's `Location Accuracy` prompt, and checks notification denial at startup setup. Each change was first driven by hand in a disposable user. `python tool/verify.py --android emulator-5554 --device-only` then passed with the APKs from the full run above (debug APK SHA-256 `cef5c5a2cd6935719d86279e614e79ce121d70c53ed0a9e87067d102f3c0a5fe`). Evidence: `prayer_app/build/verification/20261201T192313885865Z/`.

- Native alarm instrumentation and social blocker checks passed.
- With notifications revoked, setup stopped on `3 of 7`, `Notifications`, with no `Continue with Google` and no playback (`notification-denied.png`). After the grant and a return to the app, it reached `Continue with Google`, and the doctor passed.
- The locked test alarm rang with started, unmuted `USAGE_ALARM` playback, survived a cancelled delay, accepted a one-minute delay, rang again, and stopped after `I'm praying`.
- `Test history` showed `2026-12-02, Fajr: Second reminder`. The copied `saved-data.db` holds one `Fajr / green_yellow` row with `confirmed_at` set, and `prayer_instances` is empty. The visible entry and the row were compared by hand.
- The runner restored user 0 and removed its user 10. A separate listing showed only Owner.

## Signed-in checks on Pixel_API_36

Earlier the same day, with the user's approval, a release build of a tab-switch fix was signed with the upload key and installed over the signed-in app with `adb install -r`, then the original APK was restored with `adb install -r -d` and the doctor passed. That session observed a restored session opening straight to Today with five prayer times, History opening from the tab with `Missed prayers in the last 13 days`, Alarms opening, and clean tab switches from a scrolled Today. See [navigation](features/navigation.md).

## Not verified

Google sign-in itself (needs a Google account on the emulator and the build's SHA-1 registered), Settings changes to location and calculation on a device (needs a signed-in debug build; the only signed-in instance holds the user's own data), account history pagination and hosted uploads, the test tools' `Could not complete this test` message (no longer reachable on a device and untested on the host), physical audibility and routing, manufacturer restrictions, and a real reboot.
