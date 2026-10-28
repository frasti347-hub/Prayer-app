# Executed verification proof

On 21 October 2026, the refreshed skill was executed on Windows with Flutter 3.47.7, Dart 3.13.5, and the actual Android `Pixel_API_36` emulator. This is Android emulator proof, not a physical-device or hosted-account run.

## Passed device journey

From `prayer_app/`, both current APKs were built, then the complete mapped AL2 journey ran with:

```powershell
flutter build apk --debug --no-pub --android-project-arg=kotlin.incremental=false
.\android\gradlew.bat -p android :app:assembleDebugAndroidTest '-Pkotlin.incremental=false'
python tool/verify.py --android emulator-5554 --device-only
```

The [results](../../../prayer_app/build/verification/20261021T104353893837Z/results.json) record a PASS for all 29 native checks, the complete UI journey, the read-only doctor, and disposable-user cleanup. The verified APK SHA-256 is `16d69c767951ac01e344fbde4f72432aa8405fb8f26c8ceefc835a0cedb00a68`. Application code was being edited concurrently by another session, so this proof applies to that APK hash rather than subsequent source changes.

The journey started from empty Android user 11, completed onboarding, and unlocked the real debug tools. It observed denied notification access without delivery, then a successful locked-screen ring with started and unmuted playback. An empty delay was rejected without silencing the alarm. A saved one-minute delay rang again. Confirmation stopped playback, and the normal test-history screen showed the response.

The copied SQLite database contains exactly one `Fajr / green_yellow` response with a non-null confirmation time and zero real prayer instances. Action timestamps, five PNG/XML capture pairs, audio observations, native output, and `saved-data.db` remain in the [evidence directory](../../../prayer_app/build/verification/20261021T104353893837Z/). The doctor also rejected an incorrect expected user in a separate read-only check.

## Host failure and scope

The [full-run attempt](../../../prayer_app/build/verification/20261021T104000141348Z/results.json) passed analysis but stopped at two failures in `test/loading_latency_test.dart`, which appeared during concurrent work:

- `saved prayer times render while schedule refresh is held`
- `history reopening displays saved outcomes before cloud finishes`

That file and the concurrent production changes were left untouched. No full-suite pass is claimed. PostgreSQL checks were not reached in this attempt. The independent APK builds and device-only run prove the mapped alarm feature without changing its assertions.

The first manual native build used an unquoted dotted Gradle property, which Windows PowerShell split incorrectly. Quoting `'-Pkotlin.incremental=false'` fixed that command. Both logs are retained in [the session directory](../../../prayer_app/build/verification-bootstrap/).

## Cleanup and surviving evidence

The runner restored original Android user 0 and removed only its recorded user 11. An independent user listing confirmed only Owner remained. The original development APK was restored from a pre-run backup, and the doctor confirmed its SHA-256 as `51c42b60a7b672afc753ee5366b5ab786c624fa3b66bbd998e7e894359585f82`. The emulator started for this session was then stopped by its recorded serial.

After teardown, the results file, five PNG/XML pairs, native log, and copied database were reopened successfully. Session ownership, build logs, backup, and restoration doctor are retained under `prayer_app/build/verification-bootstrap/`. Evidence is local and ignored by Git.

## Remaining target checks

The emulator required a booted AVD, a disposable Android user, shell-granted exact-alarm/full-screen/overlay access, and shell denial/restoration of notifications. A physical-device run must exercise the actual permission prompts and special-access settings instead. The run used signed-out debug test tools rather than a seeded account or real location. Actual GPS, calculated real-prayer delivery, physical audibility and routing, manufacturer restrictions, locked reboot, hosted sign-in callbacks, and cloud uploads remain unverified. Host fixtures for the other mapped features were not rerun as separate feature proofs in this skill-generation session.
