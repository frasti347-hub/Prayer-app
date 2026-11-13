# Prayer app

@prayer_app/AGENTS.md

## Verify your work
Run all commands from `prayer_app/`. Flutter is on PATH.

- Quick check after any Dart change: `flutter analyze --no-pub` and `flutter test --no-pub test/<area>_test.dart`
- Before handing work back: `flutter test --no-pub`
- Full host checks (analysis, all tests, local PostgreSQL policy checks, APK builds): `python tool/verify.py`
- Android device journey: follow `.claude/skills/verify-prayer/SKILL.md` (emulator `Pixel_API_36`, `python tool/verify.py --android emulator-5554`). Never drive a physical phone.
- Native Kotlin changes (alarms, social blocker) need the device journey. A passing build or a mocked platform call does not prove alarm delivery or blocking.
- If a check can't run, say it's unverified. Don't report it as passing.

Feature map for choosing checks: `.claude/skills/verify-prayer/features/README.md`

## Subagents
- Use the `log-reader` subagent (Haiku) to read test and `verify.py` logs after a run.
- Keep code edits and judgment calls on the main model.
