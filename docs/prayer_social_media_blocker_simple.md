# Prayer-based social app blocking (plain-language guide)

## What the feature does

When the feature is on, PrayerApp watches for the social apps the user has chosen. If one of those apps is opened while the current prayer is not marked complete, PrayerApp places a blocking screen over it. The user can leave for the home screen, but reopening a selected app brings the block back. Once the prayer is completed, the selected apps work again until the next prayer period begins.

The feature has one main switch and one switch for each supported social app. Turning the main switch off stops all blocking. Turning an individual app switch off exempts only that app.

## How it decides which prayer is current

The current prayer is the latest scheduled prayer whose time has arrived. Its period ends when the next prayer time arrives, including across midnight from Isha to Fajr. That means Isha remains the current prayer overnight until Fajr begins. If PrayerApp cannot find a schedule covering the current time, it should pause blocking and ask the user to refresh the schedule.

The blocker should look at the current prayer's saved status. A status meaning “confirmed/completed after praying” unlocks the apps; any other status keeps them blocked. It should not depend on a particular button or screen, so the prayer-recording flow can change later without changing the blocker.

Use the current prayer's saved `confirmed` status as the unlock signal. The user will adjust which action records that status separately; the blocker simply reads the status and does not watch for a particular button tap.

## What happens on Android

Android does not let an ordinary app silently take control of another app. The user enables the native Accessibility service, which receives app-window changes without polling and works independently of the screens. When that app is selected and the current prayer is unfinished, a full-screen blocker appears above it.

The blocker can explain which prayer is pending and offer a way to return to PrayerApp. The user can still press Home. If they reopen the selected social app before completing the prayer, the blocker appears again. This is a focus aid; it is not a tamper-proof device restriction. Android may delay detection, stop background work on some phones, or let system screens temporarily cover the blocker.

PrayerApp already declares the Android “display over other apps” permission for its alarm experience. That permission remains for alarms; the blocker uses the accessibility service overlay. The blocker needs a new Accessibility setup step and Notification Access for media pausing. These setup steps are included in the Android implementation.

## Faster blocking, audio, and closing the app

Window-change events replace the old polling wait. A brief flash remains possible; Android cannot guarantee interception before another app opens.

While the prayer rule applies, pause supported media sessions belonging to selected apps, including background playback and attempts to resume from notifications. Leave notifications intact. Some apps cannot be paused this way, so audio control is best effort. Do not mute the phone, interrupt unrelated audio/alarms, or automatically resume media after unlocking. Missing audio-control access does not disable visual blocking.

Closing PrayerApp or removing it from Recents must not stop alarms, schedule renewal, or enabled blocking. There must be no daily launch requirement. Native Android components use saved state while screens are closed. See the [whole-app background requirements](background-operation.md).

## What the settings could look like

In Settings, add a “Prayer focus” section:

- **Block social apps until prayer is completed** — the master switch.
- A details page with Instagram, X, and Reddit switches and installation status; tap the Prayer focus row to open it.
- Permission status for **Accessibility** and optional **Notification Access**, with buttons that open the relevant Android Settings pages.
- A short explanation that Android needs these permissions and that app activity stays on the device.

Keep each app's on/off choice when the master switch is turned off. When switched back on, restore the previous choices.

## Privacy and limitations

The blocker only needs to know the foreground app's package name, the selected-app settings, and the current prayer state. Keep that information on the phone; do not upload app-usage events or build a browsing history. Show accurate service/enforcement status and a persistent notification for any foreground service, and provide a clear way to stop the feature in PrayerApp settings.

The current project is Android-focused. iOS cannot use this Android overlay design. A future iOS version would need Apple's Screen Time frameworks to request permission and apply system shields to selected apps; that is a separate native implementation.

## Permission setup on first launch

When someone opens a fresh installation for the first time, show one guided setup that offers all user-granted permissions needed by PrayerApp: location for prayer times, notifications, exact alarms, full-screen alarm access where supported, display over other apps, Accessibility access for blocking, and Notification Access for selective media pausing. Explain each purpose and provide an Enable button that opens the relevant Android prompt or settings page. Include background battery-settings guidance where useful for the device.

This is one continuous setup flow, but Android requires separate dialogs or settings pages for some permissions; they cannot all be granted with one Allow button. Check what is already granted, skip unnecessary steps, and show the result when the user returns. The user should not have to find the relevant settings themselves.

Allow the user to skip a step, clearly show which features need it, and offer a direct way to finish setup later. Granting permissions does not turn on social app blocking: the master switch and selected-app switches still control that feature. On later launches, show a setup notice only for missing or revoked access rather than repeating the entire setup.

## A typical user flow

1. On first launch, PrayerApp guides the user through its permission setup and opens the required Android permission pages.
2. The user enables the social app blocking master switch. If any required access was skipped or revoked, PrayerApp offers a direct setup shortcut.
3. The user enables switches for the social apps they want blocked.
4. A prayer period starts, and the user has not marked that prayer complete.
5. The user opens a selected app; PrayerApp displays its blocker.
6. The user can go Home or return to PrayerApp. The selected app stays covered until the current prayer is marked complete.
7. After completion, the blocker is removed. The next prayer period is evaluated independently.

## Developer handoff

For implementation details, permission names, data flow, failure handling, and integration points in this Flutter project, see [the technical design](prayer_social_media_blocker_technical.md).

Audio pausing is always part of enabled app blocking, with no separate audio toggle. Android can only pause controllable media sessions; expose missing access or unsupported playback honestly.

## Updated Settings behavior

The Settings section is named Block Apps. Turning the master switch on selects Instagram, X, and Reddit; users can then exempt individual apps. Turning the master switch off stops enforcement. Turning it on again selects all supported apps. The detail page contains only app toggles under Choose apps. Accessibility and Audio pausing access controls live in Settings > Permissions, with disclosure before opening Android Settings.
