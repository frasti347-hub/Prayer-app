# Prayer-based social app blocker — technical design

## Intent

Add an Android-first focus feature to PrayerApp. While enabled, selected social apps are covered whenever the active prayer has not reached the app's chosen completion state. The user can leave the social app for Home, but returning to a selected app causes the cover to appear again. Completion removes the cover until the next prayer period starts.

This document describes the requested overlay approach. The Android implementation follows this design; real-app and physical-device acceptance checks remain required.

## Project findings

- PrayerApp is a Flutter app with an Android Kotlin host. The README describes Android as the target; an iOS Runner project exists, but no iOS blocking feature exists.
- Prayer schedule instants and prayer outcomes live in `prayer_app.db`, managed by `DatabaseHelper`. `prayer_schedule.effective_time` stores UTC epoch milliseconds; `prayer_instances.status` stores the outcome.
- `PrayerStatus` currently includes `pending`, `firing`, `confirmed`, and `missed`. The home screen counts `confirmed` as completed and renders it as “Prayed.” The blocker must consume the current prayer's persisted status, independent of the UI/action that records it. For the user's rule, only a status that means the person has actually prayed (currently intended to be `confirmed`, or a future `completed` status) unlocks apps. Today the native alarm action “I'm praying” writes `confirmed`, so that status transition must be changed or separated before it can safely mean completed.
- Prayer alarm delivery already has a Kotlin native layer (`AlarmRuntime` / `AlarmStore`) that can update SQLite when Flutter is not running. `AlarmStore` opens `prayer_app.db` and uses a device-protected mirror for Direct Boot recovery. The blocker must observe the same durable outcome source rather than rely on a Dart controller that may not be alive.
- `SYSTEM_ALERT_WINDOW` is already declared in `android/app/src/main/AndroidManifest.xml`, and `MainActivity` exposes its current state through `prayer_app/device_settings`. Accessibility detection and media-session control are implemented in the native social package.
- Settings are rendered in `lib/screens/settings_screen.dart` through `SettingsController`. `shared_preferences` is already a dependency, but the background native service needs settings in a native-readable store or bridge.

## Recommended approach and alternatives

### Selected: AccessibilityService events and native overlay

Use a system-bound native `AccessibilityService` for `TYPE_WINDOW_STATE_CHANGED` and relevant window-change events. Evaluate the selected package against the current prayer's saved status and show a full-screen `TYPE_ACCESSIBILITY_OVERLAY` when blocked. This supersedes the Usage Access polling recommendation: no 1–2 second poll on the primary path. Events arrive after a window change, so a brief content flash remains possible. Do not promise zero-delay interception.

The accessibility overlay belongs to the service rather than an application overlay a target can suppress. Keep existing application-overlay access for alarms. Test Home, system windows, multi-window, picture-in-picture, and the service's own overlay events carefully. Request only required package/window events, without content retrieval, screenshots, text inspection, or gestures.

Google Play requires applicable accessibility declaration/review, prominent disclosure, and affirmative consent. This focus feature must not claim `isAccessibilityTool=true`.

### Alternative: Usage Access polling

Usage Access is a narrower alternative if accessibility distribution is not viable, but reintroduces polling latency. It is not the selected design. Do not request both access types without an implemented need or silently substitute polling while claiming immediate detection.

### Future iOS path: Family Controls and Managed Settings

iOS does not support displaying an Android-style overlay above arbitrary apps. A future iOS implementation would request Family Controls authorization and use Managed Settings shields (plus the necessary app/extension configuration and entitlement). The native shield is a separate design, not shared Flutter overlay code.

The repository is Android-focused, so this design selects event-driven AccessibilityService detection for v1.

## Behavior rules

1. **Master switch off:** stop monitoring and remove any blocker overlay.
2. **Master switch on, no app enabled:** do not monitor; retain per-app selections.
3. **Target app disabled:** do not cover it.
4. **No schedule period covers the current instant:** do not cover target apps; show that setup or schedule refresh is needed. A normal overnight interval is covered by Isha through the next Fajr, so it is not an unlocked gap.
5. **Current prayer status means prayed/completed** (currently intended `confirmed`; a future enum could use `completed`): remove the cover for the remainder of that prayer period.
6. **Current prayer status does not mean prayed/completed** (for example `pending`, `firing`, or `missed`): cover enabled target apps. A later prayer period becomes active at its scheduled start and uses that prayer's status.
7. **Home / app switch:** the blocker does not prevent Home. If the foreground app changes back to an enabled target while the block predicate remains true, show the blocker again.
8. **Setup or data failure:** fail open (remove the overlay, stop or suspend enforcement, and show a setup/problem state in PrayerApp). Avoid leaving the user behind a stale blocker when permission, schedule, or database state cannot be established.

The unlock predicate is status-based: read the active prayer's saved status and unlock when it is `confirmed` (or a future equivalent `completed` status). Do not couple enforcement to a specific UI button, alarm callback, or method call. The user will adjust the status-producing action separately; this is outside the blocker implementation. The blocker consumes the committed status regardless of which action recorded it.

## Prayer selection and status source

Calculate the active prayer from saved schedule windows, not from which alarm happens to be ringing:

- Use the location-calendar date associated with the saved prayer schedule.
- Choose the prayer with the greatest `effective_time` less than or equal to the current instant. Include the previous location-calendar date so Isha remains current until the next date's Fajr.
- Its period ends at the next prayer's `effective_time`, including the next date's Fajr after Isha.
- Read that prayer instance's `status` from SQLite.

The implementation must use the saved location timezone when choosing the schedule date. The times themselves are UTC epoch milliseconds, so comparisons should be against a UTC instant; do not compare formatted local-time strings. The app normally builds schedules for multiple days. If the needed row is absent or stale, suspend enforcement and surface the issue in Settings.

The native monitor should read from the same database/table as `AlarmStore`. Add a narrow read-only prayer-lock repository or query method rather than duplicate prayer outcomes into a new local database. Handle SQLite busy/closed/unavailable errors as a temporary unknown state and fail open. If a future manual completion flow can modify a prayer state outside the native alarm path, it must notify/reconcile the monitor after the committed write.

## Configuration and persistence

Configuration is device-specific and should remain local. Store:

```text
masterEnabled: Boolean
apps: Map<packageName, Boolean>
```

Use stable Android package names as keys and display names/icons only for presentation. Keep the supported app catalog explicit; add only the needed `<queries><package .../></queries>` entries to `AndroidManifest.xml` for installed-app discovery, rather than requesting broad `QUERY_ALL_PACKAGES` visibility by default. If a broader picker is later required, re-evaluate Android package visibility and Google Play policy.

Because the native service must read the configuration when Flutter is stopped, make the native side the single source of truth (for example, Kotlin `SharedPreferences` accessed through a Flutter `MethodChannel`). Flutter Settings should load/save through a `SocialBlockerRepository`; do not maintain unsynchronized copies in both Dart preferences and Kotlin preferences.

No SQLite migration is required for blocker configuration. Prayer state remains in the existing schema. Do not sync selected app names, package IDs, or usage events to Supabase.

## Android components and integration points

### Flutter

- Add a `SocialBlockerRepository` and state to `lib/state/settings_controller.dart` (or a dedicated controller if this keeps the existing settings controller small).
- Add a “Prayer focus” section in `lib/screens/settings_screen.dart` containing the master switch, supported installed-app switches, permission states, and an explanation of how monitoring/overlay is used.
- Refresh permission state when Settings resumes, as the current Settings screen already refreshes device settings on resume.
- Add Accessibility and Notification Access setup/status actions through `Settings.ACTION_ACCESSIBILITY_SETTINGS` and `Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS`. Verify the enabled service/listener on return. Retain display-over-apps access for alarms.
- Use a new method channel such as `prayer_app/social_blocker` for configuration, permission status, permission-page navigation, monitor start/stop, and status diagnostics. Keep it separate from the alarm channel.

### Android Kotlin

- Implement a native system-bound `AccessibilityService`, independent of Flutter, its Activity, and Recents. Read the existing durable config and SQLite prayer state.
- Reconcile on app-window events, service connection/reconnection, config and committed status changes, prayer boundaries, wake/unlock, and clock changes. A selected app already open at the next prayer start must become blocked without another app switch. Native boundary triggers must not depend on Dart timers.
- Use an idempotent native accessibility overlay with **Go Home** and **Go to PrayerApp**. Do not add a completion button or change the action that produces `confirmed`. Remove stale overlays on disable, unknown state, or teardown.
- Reload saved state and rebuild registrations on recovery. Android manages accessibility service binding. Any separate foreground service must use a valid type, notification, and permitted start path. Do not use silent playback or mislabel monitoring as media playback.

### Selective audio pausing

- Use an explicitly disclosed `NotificationListenerService` to obtain active media controllers through `MediaSessionManager.getActiveSessions(listenerComponent)`. Notification Access is distinct from notification-display permission; privileged `MEDIA_CONTENT_CONTROL` is not an ordinary runtime grant.
- Match controllers by package name. Request `transportControls.pause()` for supported playing sessions belonging to selected packages while the current prayer rule blocks them. Observe active-session/playback callbacks, including background starts and notification attempts to resume. Recheck all selected sessions at prayer boundaries and reconnection.
- Leave notifications intact; do not collect their text, cancel them, send global media keys, mute device volume, interrupt unrelated audio/calls/PrayerApp alarms, or automatically resume playback after unlocking.
- Some targets expose no controllable session or ignore pause. Audio control is best effort, with separate diagnostics from visual blocking. Missing Notification Access disables audio pausing only. Audio focus is not a universal selective mute and is not the fallback.

### Package and permission discovery

- Declare the accessibility service with `android.permission.BIND_ACCESSIBILITY_SERVICE` and service metadata. The user enables it in system Accessibility settings, not a runtime prompt.
- Declare the notification listener with `android.permission.BIND_NOTIFICATION_LISTENER_SERVICE`; the user grants Notification Access separately.
- Retain targeted package queries and avoid broad installed-app visibility by default.
- Visual enforcement requires master enabled, at least one selected app, Accessibility enabled, and a usable schedule. Audio pausing additionally requires Notification Access and controllable sessions.

## Data flow

```text
SettingsScreen (Flutter)
  -> SocialBlockerRepository / MethodChannel
  -> Kotlin config store + system-bound AccessibilityService

Accessibility window events -> foreground package
SQLite prayer_schedule + prayer_instances -> active prayer + status
selected package + master switch + not explicitly completed
  -> show/update accessibility overlay; pause supported selected-package sessions

PrayerAlarmRuntime commits status to SQLite
  -> monitor re-reads status
  -> current prayer status becomes confirmed/completed: remove overlay until next prayer period
```

The monitor must not rely on a Flutter engine being attached. Prayer state is already written by native alarm code when Dart is not running, and the monitor must work from that same durable state.

## Permission UX and privacy

### First-launch setup

On the first launch of a fresh installation, show a guided permission setup for all user-grantable access used by the app. This supersedes the earlier proposal to introduce blocker permissions only when the feature is enabled. The user should be guided directly to the appropriate dialogs/settings pages without having to discover them in Settings.

Include these steps where supported and required by the Android version:

1. Foreground location permission for local prayer calculations.
2. Notification permission for prayer reminders and monitoring notifications.
3. Exact alarm special access for precise prayer reminders.
4. Full-screen alarm access where applicable for alarm presentation.
5. Display over other apps for alarm presentation; the blocker uses its Accessibility service overlay.
6. Accessibility service access for event-driven blocking, with prior disclosure and consent.
7. Notification Access for selective media pausing.
8. Device-specific background battery-settings guidance where necessary; this is a settings review, not a universal runtime permission.

Android does not provide one combined dialog for all these grants. Implement one onboarding sequence that requests ordinary runtime permissions through Android dialogs and opens the appropriate system pages for special access. Existing device-settings bridge methods already cover several of these pages. Reuse those methods and add Accessibility and Notification Access when the blocker is implemented. These onboarding steps are implemented. Do not prompt for manifest-only permissions such as foreground-service declarations or wake locks, which have no user grant dialog.

Persist setup progress separately from feature configuration. For each step, explain the purpose, offer Enable and Skip, check the current grant before requesting it, and re-check when the app resumes from system Settings. Report granted, skipped, unavailable, or still missing accurately. Do not loop requests after a denial or re-open system Settings automatically on every launch. A final checklist provides direct repair buttons for incomplete steps; later, a setup notice links to any missing/revoked access.

Permission grants do not enable the blocker automatically: its master switch, selected apps, usable prayer schedule, and required grants still govern monitoring. If a user later enables a feature whose access is missing, offer a direct shortcut to complete that step. Continue allowing unrelated features to work when a step is skipped.

### Disclosure and local processing

Before opening system settings, explain in plain language:

- Accessibility access receives package/window changes and displays a blocker without screen-content retrieval.
- Notification Access permits selected-package media-session control; notification content is not collected or dismissed. Display-over-apps access remains part of alarms.
- The feature checks the package in the foreground and the current prayer status locally; it does not read social-app content or upload app activity.
- The user can disable the master switch in PrayerApp or revoke the relevant special access in Android Settings.

If Accessibility access is revoked, remove visual blocking and show a setup link. Missing Notification Access degrades audio control only. Expose actual connected/enforcing state rather than treating a saved switch as proof of operation.

## Failure cases and mitigations

| Case | Expected behavior |
|---|---|
| Accessibility access missing/revoked | Remove blocker and show setup link. |
| Notification Access missing or target ignores pause | Keep visual blocking; report audio control unavailable for that target. |
| No selected apps | Stop service while retaining the user's switches. |
| No current prayer row or stale schedule | Fail open and ask the user to refresh prayer schedule. |
| SQLite unavailable/busy | Retry briefly; do not retain a stale blocking window. |
| Monitor process killed / OEM battery policy | Restart only where platform rules permit; show the user how to restore background operation. No guarantee of tamper-proof blocking. |
| User taps Home | Allow it; re-cover a selected app if it is reopened before completion. |
| Device reboot | Restore enabled config and reconcile service only after permissions and current Android start restrictions are satisfied. |
| Current prayer status changes to a value meaning actually prayed/completed | Read the committed status and remove overlay for the rest of that prayer period, regardless of which UI flow recorded it. |
| Prayer status is `missed` | Keep blocking through that prayer period; the next prayer period is evaluated when it starts. |

## Background operation

The [whole-app background contract](background-operation.md) applies. Closing PrayerApp or removing it from Recents must not require a daily launch. Verify enforcement and prayer-boundary changes without Flutter alive; measure latency without promising zero delay. Test selective background audio pausing, notification resume attempts, preserved notifications, and uninterrupted unrelated audio.

## Acceptance criteria

- Master switch and independent app switches persist across app/device restarts.
- Fresh-install onboarding offers all applicable user-grantable permissions in one guided flow; Android-required dialogs/settings pages are opened directly, existing grants are skipped, and grant state is re-checked on return.
- Skipping a step does not cause a request loop; missing access has a direct repair button and permission setup does not automatically enable social app blocking.
- With feature off or an app excluded, that app opens normally.
- With required Accessibility access enabled, an enabled app opens behind the blocker until the user explicitly marks the active prayer complete.
- Home remains reachable; reopening a selected app restores the blocker while the rule still applies.
- The blocker unlocks when the current prayer's persisted status means actually prayed/completed; it is not tied to a specific screen or action. The next scheduled prayer is evaluated separately.
- Missing permissions, missing schedule, database errors, and service termination do not leave a stale overlay.
- Explain Accessibility and Notification Access before opening system settings. Any foreground service has an ongoing notification.
- App selection is restricted to the supported catalog; no app-usage event history or selected package list is uploaded.
- Validate detection delay, overlay behavior, battery use, reboot, permission revocation, app updates, midnight rollover (Isha/Fajr), and manufacturer-specific background restrictions on physical Android devices.

## Platform references

- [Android AccessibilityService](https://developer.android.com/reference/android/accessibilityservice/AccessibilityService)
- [Android MediaSessionManager](https://developer.android.com/reference/android/media/session/MediaSessionManager)
- [Android audio focus](https://developer.android.com/media/optimize/audio-focus)
- [Android `PACKAGE_USAGE_STATS` and `SYSTEM_ALERT_WINDOW` permissions](https://developer.android.com/reference/android/Manifest.permission)
- [Android package visibility declarations](https://developer.android.com/training/package-visibility/declaring)
- [Android foreground-service type requirements](https://developer.android.com/about/versions/14/changes/fgs-types-required)
- [Google Play AccessibilityService API policy](https://support.google.com/googleplay/android-developer/answer/10964491)
- [Apple Family Controls](https://developer.apple.com/documentation/familycontrols)
- [Apple Managed Settings shields](https://developer.apple.com/documentation/managedsettings/shieldsettings)

Audio pausing is always part of enabled app blocking, with no separate audio toggle. Android can only pause controllable media sessions; expose missing access or unsupported playback honestly.

## Updated Settings behavior

The Settings section is named Block Apps. Turning the master switch on selects Instagram, X, and Reddit; users can then exempt individual apps. Turning the master switch off stops enforcement. Turning it on again selects all supported apps. The detail page contains only app toggles under Choose apps. Accessibility and Audio pausing access controls live in Settings > Permissions, with disclosure before opening Android Settings.
