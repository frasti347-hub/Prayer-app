# Whole-app Android background operation

## Required behavior

After normal setup, PrayerApp must deliver all enabled time-driven functions without a daily app launch. Closing its screens, swiping it from Recents, locking the phone, or Android reclaiming its UI process must not make the user miss scheduled prayers. This applies across the app, not only to the blocker. This is a requirements document; it does not certify every recovery path as implemented.

Interactive screens render when opened. Their underlying scheduled work must not depend on an Activity, live provider, Flutter UI engine, or Dart timer. Background execution is task-specific, not a requirement to keep every screen or process running continuously.

## Responsibilities

| Function | Required background behavior |
|---|---|
| Prayer alarms and delays | Register with Android AlarmManager; native receivers read durable state and deliver enabled alarms while the UI is absent, including screen-off/idle operation. |
| Ringing and responses | Native alarm service handles playback; confirmation/delay actions save outcomes without an open screen. Recover valid ringing state after ordinary process loss without duplicate alarms. |
| Schedule renewal | Maintain a rolling offline horizon from saved location, timezone, calculation preferences, and overrides. Renew before exhaustion using scheduled native/background work, not the next app launch or only a successful alarm delivery. |
| Reboot, update, clock/timezone change | Restore valid registrations from durable state and reconcile schedules. Preserve the existing minimal Direct Boot alarm projection and apply recorded responses after unlock. |
| Social-app blocking | System-bound native AccessibilityService reads saved configuration/current prayer status, reacts to window changes, and reconciles on connection and prayer boundaries without Flutter running. |
| Selected-app audio | Integrated notification-listener/media-session support pauses supported selected-package playback while the rule applies, including playback started in the background. Notifications remain. |
| History and account data | Save outcomes locally first and attempt the existing direct upload when an alarm response occurs in the background. Network/session failure cannot suppress alarms or erase outcomes. Existing explicit user Retry remains; this requirement does not add automatic cloud retries. |
| Location and screen data | Use saved location for offline schedule renewal; do not add continuous background GPS. Refresh interactive data when screens open. Travel/location changes still need an appropriate location refresh. |

## Implementation rules

Persist registrations, configuration, prayer outcomes, and renewal progress. Reconcile idempotently after recovery; preserve already-rung reminder chains and user delays. Use short-lived background engines only where calculation/upload work actually requires Dart. Use appropriate foreground-service types and notifications for continuous user-visible tasks, respecting Android start restrictions; do not use silent audio as a keep-alive.

Blocking uses only the current prayer's committed `confirmed` status (or a future equivalent completion status). The action producing that status remains separate. Re-evaluate at the next prayer start even if the selected app stays open. Audio control is best effort for controllable sessions; no global mute or unrelated-player interruption.

Ordinary closing and UI process loss are supported cases. Deliberate force-stop, uninstall, and revoked access are outside this normal-use promise. Device-specific battery restrictions still require physical-device validation and accurate setup diagnostics. Do not describe unsupported paths as guaranteed.

## Current status and validation

Native alarm delivery, offline rolling-week calculations, renewal hooks, and reboot/clock recovery already exist; see [alarm implementation](alarm-implementation.md). That document records a current ringing-service process-loss recovery gap. Native blocker and selective media control are implemented; real-app and physical-device acceptance checks remain required. Remaining gaps must be fixed and verified before claiming complete compliance.

Acceptance checks must cover: UI removed from Recents; Flutter UI process reclaimed without force-stop; locked/idle phone; reboot before/after unlock; clock/timezone changes; offline operation beyond the original schedule horizon; prayer boundary while a target is already open; supported background playback and notification resume attempts. Verify alarms/delays/outcomes are neither lost nor duplicated, notifications remain intact, and unrelated audio continues. Run on physical Android devices as well as emulators. No test may rely on a daily manual app launch.

Audio pausing is always part of enabled app blocking, with no separate audio toggle. Android can only pause controllable media sessions; expose missing access or unsupported playback honestly.
