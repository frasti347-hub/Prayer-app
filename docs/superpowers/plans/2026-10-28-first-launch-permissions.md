# First-launch permissions implementation plan

**Goal:** After the three introductory pages, guide users through the permissions used by PrayerApp, once per installation. Settings remains the place to change grants later.

**Architecture:** Keep independent introduction and permission-setup completion flags. A dedicated permission screen reads Android grant state, offers each missing grant in sequence, rechecks after returning from Android Settings, and permits skipping. Reuse existing notification and device-settings bridges; request location through Geolocator.

**Scope:** Implement the user's approved app-wide first-launch setup directly in the current checkout. Preserve unrelated files and Git history. The later blocker design supersedes the proposed Usage Access addition with Accessibility service access and optional Notification Access for media control. Add these only with the implemented blocker; neither is used by the current permission flow. See [the technical blocker design](../../prayer_social_media_blocker_technical.md) and [whole-app background contract](../../background-operation.md).

## Tasks

- [x] Add regression tests for introduction -> permissions -> sign-in, interrupted setup, saved completion, settings return, denial/skip, existing grants, and small displays.
- [x] Add a permission service and sequential permission screen for location access/services, notifications, exact alarms, full-screen alarms, overlay, and battery settings.
- [x] Wire LaunchScreen to both completion flags, remove debug replay, and ensure restored sessions also pass through first-install setup.
- [x] Expose location permission in Android device status and in the existing Settings Permissions section; retain existing controls.
- [x] Run focused tests, Flutter analysis, the full Flutter suite, and an Android debug build where the local SDK permits. Review the diff and document device-only checks.

## Review focus

- Denying or skipping a grant must not trap users in a prompt loop.
- Returning from Android Settings must recheck grants without opening the next system page automatically.
- OS-granted permissions must be skipped, while unknown states must never count as granted.
- Restarting after the introduction must resume unfinished permission setup; completed setup must not replay even if grants later change.
- Restored accounts, older Android versions, and small screens must retain usable navigation.

## Progress

Implementation authorized by the user's request. No branch changes, commits, or pushes are authorized.

Validation: 186 Flutter tests passed; Flutter analysis reports no issues; Android debug APK built successfully. Independent read-only review found no actionable correctness issues. Actual Android grant dialogs and manufacturer-specific battery pages still require device testing.

Build environment: Java's socket path exceeded the usable length under the sandbox temporary directory. The successful build used a process-local JAVA_TOOL_OPTIONS override for jdk.net.unixdomain.tmpdir pointing at prayer_app/build. No machine or app configuration was changed for this workaround.
