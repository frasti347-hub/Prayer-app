# Prayer verification map

Run `python tool/verify.py` from `prayer_app/` for host checks. Add `--android emulator-5554` for a built APK, native instrumentation, and the isolated device journey. A required path that cannot run remains unverified.

- [Prayer times](prayer-times.md) covers calculation, travel, permissions, and offline use.
- [Alarms](alarms.md) covers delivery, delay, response, and playback.
- [Permissions](permissions.md) covers denied access and recovery.
- [Saved data](saved-data.md) covers durable state, rollback, and account ownership.
- [Authentication](authentication.md) covers sign-in, sessions, recovery, and sign-out.

Each run owns a new Android user. Never drive another run's user. Capture the action and resulting state. A screenshot alone cannot prove persistence or alarm playback. All device proof paths are printed by the runner and survive cleanup.
