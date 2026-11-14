# Home alarm access notice and Alarms tab cleanup

Date: 2026-11-14. Branch: `home-alarm-access-notice`.

## Intent

PrayerApp is an alarm app. When Android access that alarms need is off, alarms stop without any sign on Home. `docs/testing-audit.md` (Permissions) lists this as a product gap before launch. Home should say when prayer alarms cannot ring and give one tap to fix it.

The same change also simplifies the Alarms tab by removing the "Upcoming alarms" section.

## Goals

- Home shows a notice when at least one alarm-critical access is off and at least one prayer alarm is on.
- The notice names what is missing in plain words and has one action that opens the right Android page.
- The notice rechecks on every Home trigger and disappears once access is back, without a restart.
- The Alarms tab no longer shows the "Upcoming alarms" section.

## Non-goals

- Full-screen alarms, display over other apps, and battery access do not trigger the notice. Without full-screen access the alarm still rings as a notification, and Settings already calls that state "ready".
- Scheduling errors and "zero alarms queued" are not part of this notice.
- No native Kotlin changes.

## Anti-goals

- A notice that claims alarms cannot ring when the status read failed or was incomplete.
- A second permission-check path next to the existing ones.
- Home and Settings disagreeing about whether reminders are ready.

## Decisions (from the user)

- Alarm-critical access is notifications (including a blocked alarm channel) and exact alarms. This matches `AlarmDeliveryStatus.ready`.
- Approach 1: `HomeController` owns the check.
- Remove the "Upcoming alarms" heading, its dated day lists, and its "No alarms queued" card. Keep the "NEXT ALARM" panel and the next ring time on each prayer row.
- Work happens on branch `home-alarm-access-notice`. Changes go to the running emulator app through Dart MCP hot reload or hot restart.

## Approaches considered

1. `HomeController` gets an injected status loader, like `loadAlarmPreferences`, defaulting to `PrayerAlarmService.instance.status()`. It reads during `refresh()` and exposes what is missing. A small notice widget on Home renders it. It inherits all Home triggers: open, the one-minute timer, resume, and return from Settings (`didPopNext`). Chosen.
2. A self-contained widget like `HistoryUploadNotice`, with its own resume listener and timer. It repeats existing triggers, misses the return-from-Settings refresh unless wired separately, and needs its own read of which alarms are on. Not chosen.

## Design

- Status read: reuse the `prayer_app/alarms` `status` call. `AlarmDeliveryStatus.fromMap` currently turns a missing key into false. The Home check counts access as missing only when the native map returns an explicit `false` for `notifications` or `exact`. A thrown or incomplete read keeps the last known notice state; before any successful read, no notice shows.
- Enabled alarms: use the preferences `HomeController` already loads. If preferences have not loaded, no notice shows.
- Wording names the missing access, for example "Prayer alarms can't ring. Notifications are off." or "...Exact alarms are off." Both missing names both.
- Action:
  - Only notifications missing: `PrayerAlarmService.requestNotifications()`, which shows the prompt or the notification page.
  - Only exact alarms missing: open `DeviceSetting.exactAlarms` through `DeviceSettingsService`.
  - Both missing: push `AppPermissionsScreen` with a `SettingsController`.
  - After the action, Home refreshes again (resume or route return already triggers this).
- Look: a Home panel placed with the other Home notices, following `design-guidelines.md` (palette from `HomePalette`, 48 px touch target, readable at 3.2x text). The pick-flutter-library skill is checked before building it.
- Alarms tab: delete the section and its unused helpers (`_upcomingDay`, `_date` if unused, `_sameDay` if unused). Update the "Manage prayer alarms" subtitle in `alarm_settings.dart`, the Alarms line in `design-guidelines.md`, and the test that expects the heading.

## Tests (written first)

- Controller: notice state for each of notifications off, exact off, both off, all on, all prayer alarms off, read throws, and keys missing; the state clears on the next refresh after access returns.
- Home widget: the notice text and the action for each missing case; no notice when the read fails.
- Alarms screen: no "Upcoming alarms" heading; "NEXT ALARM" still shows.

## Left to the builder

- Exact notice copy and icon, within the guidelines.
- Where the missing-key handling lives (a nullable read beside `AlarmDeliveryStatus` or a field on it), as long as Settings behavior does not change.
