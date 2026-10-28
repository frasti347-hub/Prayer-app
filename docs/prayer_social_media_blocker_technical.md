# Prayer-based social app blocker — technical design

## Intent

Add an Android-first focus feature to PrayerApp. While enabled, selected social apps are covered whenever the active prayer has not reached the app's chosen completion state. The user can leave the social app for Home, but returning to a selected app causes the cover to appear again. Completion removes the cover until the next prayer period starts.

This document describes the requested overlay approach. It is a design for integration; it does not implement the feature.

## Project findings

- PrayerApp is a Flutter app with an Android Kotlin host. The README describes Android as the target; an iOS Runner project exists, but no iOS blocking feature exists.
- Prayer schedule instants and prayer outcomes live in `prayer_app.db`, managed by `DatabaseHelper`. `prayer_schedule.effective_time` stores UTC epoch milliseconds; `prayer_instances.status` stores the outcome.
- `PrayerStatus` currently includes `pending`, `firing`, `confirmed`, and `missed`. The home screen counts `confirmed` as completed and renders it as “Prayed.” The blocker must consume the current prayer's persisted status, independent of the UI/action that records it. For the user's rule, only a status that means the person has actually prayed (currently intended to be `confirmed`, or a future `completed` status) unlocks apps. Today the native alarm action “I'm praying” writes `confirmed`, so that status transition must be changed or separated before it can safely mean completed.
- Prayer alarm delivery already has a Kotlin native layer (`AlarmRuntime` / `AlarmStore`) that can update SQLite when Flutter is not running. `AlarmStore` opens `prayer_app.db` and uses a device-protected mirror for Direct Boot recovery. The blocker must observe the same durable outcome source rather than rely on a Dart controller that may not be alive.
- `SYSTEM_ALERT_WINDOW` is already declared in `android/app/src/main/AndroidManifest.xml`, and `MainActivity` exposes its current state through `prayer_app/device_settings`. Usage Access is not currently present.
- Settings are rendered in `lib/screens/settings_screen.dart` through `SettingsController`. `shared_preferences` is already a dependency, but the background native service needs settings in a native-readable store or bridge.

## Recommended approach and alternatives

### Recommended: Usage Access + Android application overlay

Use `UsageStatsManager` / `UsageEvents` to detect foreground-package transitions, with Usage Access granted by the user. While the feature is active, a foreground service processes events and, when a selected app is foregrounded during an unfinished prayer period, displays a full-screen `TYPE_APPLICATION_OVERLAY` blocker. This matches the requested experience and avoids using AccessibilityService when a narrower platform API is available.

Trade-offs: the user must grant two special settings permissions; event detection is not instantaneous or guaranteed on every OEM; a foreground service requires a persistent notification and must meet the app's target-SDK and Play policy requirements. An application overlay is not a tamper-proof operating-system shield.

### Alternative: AccessibilityService detection

An AccessibilityService can react to window changes and launch a blocker screen. It may offer more event-like detection, but it requests more powerful access than usage-event monitoring. Google Play requires a declaration and a prominent in-app disclosure and affirmative consent for non-accessibility use, and instructs developers to prefer narrower APIs when possible. Do not adopt this path unless Usage Access proves insufficient and policy review supports the use.

### Future iOS path: Family Controls and Managed Settings

iOS does not support displaying an Android-style overlay above arbitrary apps. A future iOS implementation would request Family Controls authorization and use Managed Settings shields (plus the necessary app/extension configuration and entitlement). The native shield is a separate design, not shared Flutter overlay code.

The repository is Android-focused, so this design selects the first option for v1.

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
- Add an explicit `Usage Access` device-setting/open action. `Settings.ACTION_USAGE_ACCESS_SETTINGS` opens the system page; re-check `AppOpsManager` / usage access after the user returns. Keep the existing display-over-apps page and reuse `Settings.canDrawOverlays()`.
- Use a new method channel such as `prayer_app/social_blocker` for configuration, permission status, permission-page navigation, monitor start/stop, and status diagnostics. Keep it separate from the alarm channel.

### Android Kotlin

- Add a native foreground monitor service and a small policy component that evaluates the current package against selected package names and the active prayer state.
- Consume `UsageEvents` incrementally using a timestamp cursor. While active, poll at a modest interval (starting point: 1–2 seconds) and measure battery impact on real devices. The service should use an ongoing notification stating that PrayerApp is enforcing the enabled prayer focus rule and linking to its settings.
- On Android 14+, declare a valid foreground-service type and permission for the actual use, and provide the Play Console declaration if required. Do not label this monitor as `mediaPlayback` simply because the existing alarm audio service uses that type. Verify start restrictions and service behavior against the current target SDK; Android 15 background-start restrictions may also affect restart logic.
- Show the blocker as a full-screen, non-touch-through `TYPE_APPLICATION_OVERLAY` window. It should display the prayer name and a concise reason, with actions such as **Go to PrayerApp** and **Go Home**. Do not place a completion button here unless that action is intentionally the canonical prayer-completion flow.
- Make overlay creation/removal idempotent. On permission revocation, feature disable, non-target foreground app, explicit prayer completion, service shutdown, or process recovery, reconcile the window so it cannot remain stale.
- Restart/reconcile monitoring after user enable, device restart if permitted by current Android foreground-service rules, permission return, and app update. A stopped or force-stopped app cannot promise uninterrupted enforcement; explain the active state in Settings.

### Package and permission discovery

- Declare `android.permission.PACKAGE_USAGE_STATS` and send the user to Usage Access settings; this is special access granted in system Settings, not an ordinary runtime permission dialog.
- The overlay manifest declaration already exists. Check its grant using `Settings.canDrawOverlays()` and open `Settings.ACTION_MANAGE_OVERLAY_PERMISSION` when needed.
- Query only the known supported social-app packages needed for the feature. Keep catalog changes aligned with manifest package-visibility declarations and Android 11+ filtering.
- Do not start the monitor until the master switch is on, at least one app is enabled, both permissions are granted, and a usable prayer schedule exists.

## Data flow

```text
SettingsScreen (Flutter)
  -> SocialBlockerRepository / MethodChannel
  -> Kotlin config store + foreground monitor service

UsageEvents -> foreground package
SQLite prayer_schedule + prayer_instances -> active prayer + status
selected package + master switch + not explicitly completed
  -> show/update overlay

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
5. Display over other apps for the alarm/blocker overlay.
6. Usage Access for identifying selected social apps in the foreground.
7. Device-specific background battery-settings guidance where necessary; this is a settings review, not a universal runtime permission.

Android does not provide one combined dialog for all these grants. Implement one onboarding sequence that requests ordinary runtime permissions through Android dialogs and opens the appropriate system pages for special access. Existing device-settings bridge methods already cover several of these pages. Reuse those methods and add Usage Access. Do not prompt for manifest-only permissions such as foreground-service declarations or wake locks, which have no user grant dialog.

Persist setup progress separately from feature configuration. For each step, explain the purpose, offer Enable and Skip, check the current grant before requesting it, and re-check when the app resumes from system Settings. Report granted, skipped, unavailable, or still missing accurately. Do not loop requests after a denial or re-open system Settings automatically on every launch. A final checklist provides direct repair buttons for incomplete steps; later, a setup notice links to any missing/revoked access.

Permission grants do not enable the blocker automatically: its master switch, selected apps, usable prayer schedule, and required grants still govern monitoring. If a user later enables a feature whose access is missing, offer a direct shortcut to complete that step. Continue allowing unrelated features to work when a step is skipped.

### Disclosure and local processing

Before opening system settings, explain in plain language:

- Usage Access lets PrayerApp identify whether one of the enabled apps is currently open.
- Display over other apps lets PrayerApp place its prayer reminder screen above that app.
- The feature checks the package in the foreground and the current prayer status locally; it does not read social-app content or upload app activity.
- The user can disable the master switch in PrayerApp or revoke either special access in Android Settings.

If either permission is revoked while enabled, suspend blocking, remove the overlay, and show “Needs setup” rather than claiming the feature is active.

## Failure cases and mitigations

| Case | Expected behavior |
|---|---|
| Usage Access or overlay access missing/revoked | Stop enforcement, remove overlay, show setup status and settings link. |
| No selected apps | Stop service while retaining the user's switches. |
| No current prayer row or stale schedule | Fail open and ask the user to refresh prayer schedule. |
| SQLite unavailable/busy | Retry briefly; do not retain a stale blocking window. |
| Monitor process killed / OEM battery policy | Restart only where platform rules permit; show the user how to restore background operation. No guarantee of tamper-proof blocking. |
| User taps Home | Allow it; re-cover a selected app if it is reopened before completion. |
| Device reboot | Restore enabled config and reconcile service only after permissions and current Android start restrictions are satisfied. |
| Current prayer status changes to a value meaning actually prayed/completed | Read the committed status and remove overlay for the rest of that prayer period, regardless of which UI flow recorded it. |
| Prayer status is `missed` | Keep blocking through that prayer period; the next prayer period is evaluated when it starts. |

## Acceptance criteria for a future implementation

- Master switch and independent app switches persist across app/device restarts.
- Fresh-install onboarding offers all applicable user-grantable permissions in one guided flow; Android-required dialogs/settings pages are opened directly, existing grants are skipped, and grant state is re-checked on return.
- Skipping a step does not cause a request loop; missing access has a direct repair button and permission setup does not automatically enable social app blocking.
- With feature off or an app excluded, that app opens normally.
- With both permissions granted, an enabled app opens behind the blocker until the user explicitly marks the active prayer complete.
- Home remains reachable; reopening a selected app restores the blocker while the rule still applies.
- The blocker unlocks when the current prayer's persisted status means actually prayed/completed; it is not tied to a specific screen or action. The next scheduled prayer is evaluated separately.
- Missing permissions, missing schedule, database errors, and service termination do not leave a stale overlay.
- Usage Access and overlay explanations appear before opening system settings, and active monitoring is disclosed through an ongoing notification.
- App selection is restricted to the supported catalog; no app-usage event history or selected package list is uploaded.
- Validate detection delay, overlay behavior, battery use, reboot, permission revocation, app updates, midnight rollover (Isha/Fajr), and manufacturer-specific background restrictions on physical Android devices.

## Platform references

- [Android `UsageStatsManager`](https://developer.android.com/reference/android/app/usage/UsageStatsManager)
- [Android `PACKAGE_USAGE_STATS` and `SYSTEM_ALERT_WINDOW` permissions](https://developer.android.com/reference/android/Manifest.permission)
- [Android package visibility declarations](https://developer.android.com/training/package-visibility/declaring)
- [Android foreground-service type requirements](https://developer.android.com/about/versions/14/changes/fgs-types-required)
- [Google Play AccessibilityService API policy](https://support.google.com/googleplay/android-developer/answer/10964491)
- [Apple Family Controls](https://developer.apple.com/documentation/familycontrols)
- [Apple Managed Settings shields](https://developer.apple.com/documentation/managedsettings/shieldsettings)
