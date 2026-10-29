# Social blocker implementation plan

**Goal:** Block Instagram, X, and Reddit during an unconfirmed current prayer, including supported media playback; expose master and per-app controls.

**Architecture:** Flutter Settings uses one native MethodChannel and native preferences. Android AccessibilityService owns overlay enforcement; NotificationListenerService owns selective media pausing. Read prayer windows from the existing SQLite database; fail open for missing or invalid data.

**Spec:** ../prayer_social_media_blocker_technical.md, with the user's integrated audio requirement.

- [x] Native configuration, prayer rule, accessibility overlay, media callbacks, manifest and bridge. Check overnight selection, confirmed unlock, missing schedule, toggles and teardown.
- [x] Flutter Settings master row and detail screen for Instagram, X, Reddit, disclosure and permission shortcuts. Persist selections independently of master state; refresh on resume.
- [x] Build, analyze, exercise targeted tests, install and open emulator. Report Android audio limitations and device-only verification gaps.

Channel `prayer_app/social_blocker`: `getStatus`, `setEnabled` {enabled}, `setApp` {package, enabled}, `openAccessibility`, `openNotificationAccess`. Status: enabled, accessibility, audioAccess, serviceRunning, prayer (nullable string), blocked, problem (nullable string), apps (list of {package,name,enabled,installed}). Native owns all configuration. Default master and all selections off. App IDs: com.instagram.android, com.twitter.android, com.reddit.frontpage.

No new branch or feature commit without permission. Existing prayer confirmation semantics remain status-based. User explicitly requested implementation following the existing design.

## Verification

2026-10-30: Flutter analyze clean; 230 Flutter tests passed; debug APK built and installed on Pixel_10_Pro (emulator-5554); 12 native blocker checks passed. Settings/detail screen visually inspected in emulator. Actual Instagram/X/Reddit playback, transient system windows, and physical-device recovery checks remain manual acceptance items; those apps are not installed in the emulator.
