# Prayer verification map

Run `python tool/verify.py` from `prayer_app/` for host checks. Add `--android emulator-5554` for a built APK, native instrumentation, and the isolated device journey. A required path that cannot run remains unverified.

## Baseline preconditions

- Follow the parent skill's launch, APK backup, doctor, and cleanup instructions.
- Use an API 33+ development emulator exclusively. The runner creates an empty Android user and records ownership before switching to it.
- Normal app initialization creates local storage. No account, location, schedule, or cloud history is seeded by the device runner.
- Startup setup requires every prayer permission on every launch, with no skip. The runner grants them through the shell for its user.
- The test-alarm journey is usable from signed-out onboarding. A journey requiring a real schedule or account must report the missing precondition, rather than replace it with test history.
- Separate host fixtures from device proof. Widget tests replace existing external-service boundaries; native instrumentation seeds disposable prayer rows.

## Features

- [Prayer times](prayer-times.md) covers calculation, travel, permissions, and offline use.
- [Alarms](alarms.md) covers delivery, delay, response, and playback.
- [Permissions](permissions.md) covers denied access and recovery.
- [Saved data](saved-data.md) covers durable state, rollback, and account ownership.
- [Authentication](authentication.md) covers sign-in, sessions, recovery, and sign-out.
- [Prayer history](history.md) covers both Today entry points, labelled outcomes, pagination, missed totals, and separate test history.
- [Tab navigation](navigation.md) covers bottom-bar switching, its timeline, and switching from a scrolled page.
- [Home screen widgets](widgets.md) covers the two Android widgets, their marks, and updates while the app is closed.

## Driving and proof conventions

Match enabled accessibility labels exactly on Android. Host widget recipes use checked-in Flutter finders. Preserve action timestamps, screenshots and fresh XML, logs, build identity, audio observations, and copied data as appropriate. Each feature file lists entry points separately; a test-alarm proof does not cover the Alarms page or a hosted-account path.

Required assertions or preconditions that fail remain failures. Report a missing entry point with its attempted command and cause. Never claim a skipped entry point passed through another path. Do not include real account credentials in artifacts.

Each run owns a new Android user. Never drive another run's user. Capture the action and resulting state. A screenshot alone cannot prove persistence or alarm playback. All device proof paths are printed by the runner and survive cleanup.
