# Permission Prompts Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Prompt only after checking real permission status, at launch/login and blocker activation.

**Architecture:** Reuse PermissionSetupScreen with prayer/blocker scopes and a PermissionGate that continues silently when grants are present. Launch and authentication routes use the prayer gate. The blocker switch waits for a scoped route, then rechecks before writing enabled state.

**Tech Stack:** Flutter, existing Android method channels, flutter_test.

**Spec:** ../specs/2026-11-04-permission-prompts-design.md

## Global Constraints

Preserve existing work. No branches, commits or pushes without permission. Android grant controls and blocker disclosures remain intact. A skipped permission is reconsidered at the next entry. Unknown status must offer Retry.

## Review Focus

- All granted: no setup flash or permission request.
- Old completion/skipped preferences cannot suppress a missing grant.
- Returning from Settings advances without opening another settings page automatically.
- Blocker cancellation/read failure leaves the master switch off.
- Duplicate taps and asynchronous lifecycle refreshes cannot enable without both grants.

### Task 1: Scoped permission screens and entry gates

Files: lib/screens/permission_setup_screen.dart, lib/screens/launch_screen.dart, lib/main.dart, test/permission_setup_test.dart, test/onboarding_test.dart, test/auth_flow_test.dart.

- [x] Write regressions for fresh checks, granted scopes, unknown statuses, and launch/login checks; run to observe failures.
- [x] Add PermissionScope and PermissionGate; restrict setup to its scope, use per-visit skips, and recheck before Enable.
- [x] Replace completion preference bypass at launch; wrap authenticated transitions with the prayer gate.
- [x] Run flutter test on the affected screen and auth tests; expect all passing.

### Task 2: Gate blocker activation

Files: lib/widgets/social_blocker_settings.dart, lib/widgets/social_blocker_permissions.dart, test/social_blocker_test.dart.

- [x] Write tests for both grants, missing grants, cancellation, and failed checks; observe failures.
- [x] Check current blocker status on activation, show only missing scoped prompts, then recheck both grants before enabling. Recheck manual permission rows before disclosure.
- [x] Run affected tests and flutter analyze; expect all passing. Review diff against the approved behavior.

Execution: inline in the existing approved workspace/branch. The user's November 5 instruction authorizes fixing battery access first, then committing and pushing both changes together on App-block-perms.


## Completion evidence

- Full Flutter suite after battery follow-up: 262 tests passed.
- flutter analyze --no-pub: no issues.
- Android debug build installed and launched on emulator-5554.
- Independent review identified cancellation and post-disclosure races; both reproduced with failing tests and fixed. Repeated lifecycle completion also reproduced and fixed with a completion guard.
- Existing UI tests now explicitly mock granted access instead of depending on the removed completion bypass.
- Original implementation was handed off without Git changes; the user subsequently authorized a combined commit and push after the battery fix.

## Battery follow-up

- Read ActivityManager.isBackgroundRestricted on Android 28+ instead of the unrelated Doze exemption. Older Android versions do not expose that user restriction check.
- Skip initially enabled battery access, retain a just-enabled step for explicit Next, and recheck before continuing.
- Regression test observed failing before implementing the Next transition, then passed. Full suite: 262 passing; analysis: no issues. Focused independent battery review found no important issues. Android debug build passed and was installed on emulator-5554 without opening PrayerApp or granting permissions.

## Automatic battery continuation (November 5)

The user replaced the explicit Next requirement with automatic advancement, consistent with the other permission screens. Remove the battery-only confirmation state and button, retain current-status checks and denial behavior, and verify the updated regression test plus the permission/auth/blocker tests. Prior combined checkpoint is committed and pushed at 785a825; the user approved committing and pushing this battery follow-up separately before any blocker fix.

Follow-up verification: all 40 permission/onboarding/auth/blocker tests passed; flutter analyze --no-pub reports no issues.
