# Prayer app testing audit

Audit date is 21 October 2026. The initial working tree was clean at `f88b9c1`. No branch, commit, merge, or push was made. Generated macOS registration changes from Flutter tooling were restored.

After verification, the normal `.env`-configured development APK was rebuilt and restored on the emulator. Its original owner was restored, audit-created users were removed, and the emulator started for this session was stopped. Evidence remains in the workspace.

## Run the checks

From `prayer_app/`, run:

```powershell
python tool/verify.py
python tool/verify.py --android emulator-5554
```

The first command runs analysis, all Flutter tests, and the local PostgreSQL policy tests. The second also builds debug and native-test APKs, creates a disposable Android user, runs native instrumentation, and drives the real app through its test-alarm journey. It requires a booted development emulator with API 33 or later. It installs a debug APK without hosted credentials. Use `run-android.ps1` afterward for your normal `.env` configuration.

Each run writes logs and `results.json` to its printed `build/verification/<UTC timestamp>/` directory. Device runs also retain screenshots, accessibility XML, and a copied SQLite database. Ownership metadata is written before device interaction so interrupted runs can be recovered. Any failed assertion, unavailable prerequisite, or failed cleanup returns a nonzero exit code.

The maintained recipes are in [the verification skill](../.claude/skills/verify-prayer/SKILL.md) and [feature map](../.claude/skills/verify-prayer/features/README.md). Use `/maintain-verification-skill` when user flows change.

## Results and evidence

The baseline passed static analysis, all 183 existing Flutter tests, and 14 local PostgreSQL policy and constraint checks. The audit adds five Flutter tests. All 188 passed on the changed sources. Debug and Android instrumentation APKs built. The corrected native suite passed all 29 integration checks on Pixel API 36, x86_64.

The finished full command passed on API 36. Its [result file](../prayer_app/build/verification/20261021T102105459667Z/results.json) records every host check, both APK builds, all 29 native checks, the complete device journey, and successful cleanup. It also records started and unmuted playback on both rings, no playback after confirmation, and the saved `Fajr / green_yellow` response.

The earlier [completed device-only result](../prayer_app/build/verification/20261021T101626377450Z/results.json) also passed. Earlier failed runner attempts remain as diagnostic evidence and are not counted as passes.

Baseline logs are under `prayer_app/build/testing-audit/`. `regression-before.log` contains the two expected failures before the production fix. `regression-after.log` contains 29 passing schedule and database tests after the fix. `auth-journey.log` and `journey-host.log` contain the focused journey results.

## Reproduced defects and verified fixes

### Failed saves changed settings without changing prayer times

Changing calculation method or location saved `prayer_calculation_settings` before the timetable transaction. A failed timetable write left new settings paired with the old schedule.

The reproduction creates an SQLite trigger that rejects a schedule update, then changes the method or location. Before the fix, the calculation case read Egyptian instead of Karachi and the location case read Los Angeles instead of Karachi after the save threw. Both failures are in `regression-before.log`.

`DatabaseHelper.saveCalculatedSchedules` now saves the associated settings in the same transaction as schedules and instances. `PrayerScheduleService` no longer saves settings before that transaction. Both failure cases now retain the old settings, schedules, and outcomes. The calculation test also removes the fault and verifies that a retry saves the new timetable. No schema change or data migration is needed.

### Native recovery tests crashed when fallback audio used a backup tone

In a fresh Android user, the default ringtone can be unavailable. `AlarmPlayback` correctly falls back to a backup tone, but the native recovery test cast its absent private media player to `MediaPlayer`. The process crashed instead of returning an actionable test failure.

The reproduction is the old native test APK in a newly created emulator user. Failed instrumentation logs include `build/verification/20261021T100259304044Z/native.log`. The crash identified `AlarmInstrumentation.kt`'s player cast. The recovery cases now use their own temporary WAV. The missing-ringtone fallback case remains separate. Exceptions from main-thread fault injection return to the test thread, and the WAV is deleted afterward. All 29 native checks subsequently passed in fresh users.

### The interactive helper could read stale accessibility state

The existing helper reused a fixed XML filename and read it even when Android reported a null root during a screen transition. During the audit, it printed a prior Alarms screen while the new user's current screen was the lock screen.

The helper now requests a unique XML file, requires Android's dump-success marker, and deletes that temporary file. It also requires an explicit non-owner `--user` and checks the current user before every operation. The full runner uses the same fresh-dump rule. `helper-owner-rejection.log` records rejection of user 0. Subsequent journey captures came from fresh XML files.

## Tested behavior by priority

### Prayer-time correctness

- The five prayer times match the published Adhan reference fixture. Calculation methods and Asr settings update the timetable.
- Tests cover Karachi local midnight, New York DST, and travel from Auckland to Honolulu with existing overrides and a confirmed response.
- Saved location supports offline generation of later days. Invalid coordinates, unknown timezones, and incomplete schedules are rejected.
- Failed location and calculation saves roll back settings and timetable together.

### Alarm delivery

- Native tests cover stale and duplicate callbacks, repeated responses, saved delays, next-prayer boundaries, Fajr sunrise, offsets, disabled prayers, registration identity, restoration state, and journal replay.
- Native audio tests cover a missing selected ringtone, recovery after pause or player failure, and explicit stop without queued recovery restarting it.
- The device journey uses the normal debug UI and Android alarm callback. Its required assertions include lock-screen alarm UI, started and unmuted alarm-stream playback, rejected zero-minute delay without silence, a saved one-minute delay that rings again, confirmation, stopped playback, and a durable second-reminder test result.
- Flutter tests cover alarm toggles, timing edits, ringtone selection and preview cleanup, error states, and constrained layouts.

The test alarm writes to `prayer_test_records`. The native suite uses disposable synthetic prayer rows. These checks complement each other. They do not prove one continuous calculated real-prayer-to-cloud journey.

### Permissions

- Host tests cover denied and permanently denied location, disabled services, timeouts, retries, and persisted fallback.
- Host alarm tests cover notification request completion, blocked channels, exact-alarm access, full-screen and overlay shortcuts, and refresh after resume.
- The device journey revokes notifications before launch, requires a visible scheduling error without ringing through the delivery window, restores access, and then requires successful delivery.

Home still has no alarm-permission health notice. Users must review Settings > Prayer reminders. Adding a Home notice is a product gap, separate from the tested permission controls.

### Saved data

- Tests cover schema upgrades, database reopen, transaction rollback, overrides, delayed or completed prayer preservation, and timezone travel.
- The new upload journey starts offline, switches accounts, verifies that the other account cannot retry the response, returns to its owner, and verifies one successful upload using the original response timestamp.
- The device journey copies the database after stopping its own app and checks the persisted test result and absence of real-prayer mutations.

Local prayer settings and outcomes are device-wide. Cloud retry ownership is fixed when a prayer starts. Signing into another account does not adopt those outcomes. Signed-out responses remain local. The review suggested adopting them on later sign-in, but that would change account ownership semantics and risk uploading another person's data. This audit preserves the existing rule and reports it explicitly.

### Authentication

- The new Flutter UI journey follows onboarding, rejected credentials, corrected credentials, Today, Settings, Log out, and Back. It verifies that private routes cannot return after logout.
- Existing tests cover sign-up confirmation, session restoration, recovery callback precedence, password updates, callback errors, validation, and double-submission protection.
- Supabase service tests exercise real client request generation through mock HTTP. History tests check user changes during requests and failed reads or writes.
- The checked-in migration passes 14 local PostgreSQL ownership and constraint checks, including isolation between two account IDs.

No real account was created, emailed, or modified. No hosted database was changed. Authentication UI tests use the existing fake service boundary. They do not prove live email delivery or Android OAuth callbacks.

## Remaining verification

### Physical Android phone

Use at least one current Pixel and one manufacturer device with battery restrictions. Run the following checks against a normally configured build and an isolated test account:

1. Allow approximate location, then precise location. Compare the displayed timetable and calculation choices with the intended local convention. Disable GPS and network, relaunch, and verify saved times.
2. Deny notifications and exact alarms. Restore them through the app's Android shortcuts. Test a blocked notification channel, revoked full-screen access, and overlay access while another app is active.
3. Let a real calculated prayer alarm ring while locked and after the app process dies. Verify audible output, vibration where applicable, volume changes, Bluetooth or headphones, competing audio, and DND behavior.
4. Delay a prayer, wait for the saved due time, confirm it, and verify one local outcome and one account history entry. Test Fajr's sunrise cutoff and another prayer's next-prayer cutoff.
5. Leave the device idle overnight. Test battery saver and manufacturer background restrictions. Force-stop, reopen, and confirm alarms are restored.
6. Reboot with a pending alarm. Check delivery before first unlock, response journal replay after unlock, and absence of duplicate ringing or outcomes.

Emulator audio state cannot prove physical audibility, routing, or manufacturer behavior. Native restoration fixtures do not prove an actual locked boot. An earlier installed APK logged a media-playback foreground-service boot error when this emulator first started. That happened before the audit APK was installed, so its source provenance is unknown. Reboot remains an explicit release blocker until reproduced or cleared on the current build.

### Hosted services and additional devices

- Verify real email sign-up and confirmation, invalid or expired recovery links, password update, persistent session restore after process death, and sign-out with no stale account upload.
- Configure and test the Google provider and callback. Missing provider configuration cannot be resolved by a local fake-auth test.
- Recheck the deployed RLS migration with two test accounts. Local PGlite tests do not prove the hosted deployment matches it.
- Run API 33 and API 34 or 35 emulator checks for permission differences. API 36 was exercised. The configured Pixel 10 Pro AVD could not start because its Android 37.1 16 KB system-image directory is absent. `prayer_app/build/testing-audit/api37-launch.log` and `api37-launch-error.log` record the exact launch error. That target remains unverified.
- Add integration coverage for a schedule rebuild concurrent with a native response, background token refresh races, and renewal queue timeouts. Source review identified these as unverified risks, not reproduced defects.
- Android is the supported product described by the repository. The generated iOS and desktop project directories were not treated as supported user flows.

## Review and decision trail

The designed workflow is in [testing-workflow.md](testing-workflow.md). The append-only trail is in [.audit/testing-decisions.tsv](../.audit/testing-decisions.tsv). Its correction row replaces estimated early timestamps with the actual evidence-file times.

Build the Lever produced `tool/verify.py` instead of a manual-only checklist. Test Behavior, Not Implementation shaped assertions around visible navigation, timestamps, saved rows, and alarm audio. Fix Root Causes moved settings into the timetable transaction. Prove It Works required real Android playback and persisted SQLite evidence alongside host tests.

Independent GPT-6.1-Sol review accepted the production fix and found runner issues around interrupted-run metadata, independent cleanup, and observing denied alarms through their delivery window. Those issues were corrected before the final run. No actionable comment findings were reported. The DeepSeek alarm/auth source review informed the remaining gaps. Automatic approval review declined a separate external design review, so that design review used Codex instead.

GPT-6-Luna independently checked the result counts, evidence files, and report claims. Its requested changes were to call native results checks, link completed results directly, and avoid calling the ongoing final run complete. Those corrections are reflected here. No workspace transcript file was available, so the trail review used the live conversation and referenced artifacts rather than claiming a separate transcript audit.
