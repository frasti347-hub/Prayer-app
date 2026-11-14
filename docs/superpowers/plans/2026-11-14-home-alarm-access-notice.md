# Home Alarm Access Notice Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show a notice on Home when notifications or exact alarms are off while a prayer alarm is on, with one action that fixes it, and remove the "Upcoming alarms" section from the Alarms tab.

**Architecture:** `AlarmDeliveryStatus` learns whether the native read was complete and which alarm-critical access is off. `HomeController` reads that status on every refresh through an injected loader and exposes the blocked access. A new `AlarmAccessNotice` widget on Home renders it and runs the fix action.

**Tech Stack:** Flutter, Dart, flutter_test, existing `prayer_app/alarms` and `prayer_app/device_settings` method channels.

**Spec:** `docs/superpowers/specs/2026-11-14-home-alarm-access-notice-design.md`

## Global Constraints

- Alarm-critical access is notifications (including a blocked alarm channel) and exact alarms only. Full-screen, overlay and battery never trigger the notice.
- Count access as missing only on an explicit native `false`. A thrown or incomplete read keeps the last known state. No notice before the first complete read.
- No notice unless at least one loaded `PrayerAlarmConfig` has `enabled == true`.
- No native Kotlin changes. No new pub dependency without the pick-flutter-library skill.
- Do not commit, push, or switch branches. Work stays on `home-alarm-access-notice`. Leave the generated plugin registrant files under `linux/` and `windows/` alone.
- After each task, apply it to the running emulator app through Dart MCP: `hot_restart` when `HomeController` or `main.dart` changed, otherwise `hot_reload`. Then call `get_runtime_errors`.
- Run commands from `prayer_app/`.

## Review Focus

- A status read throws on resume after the notice was showing: the notice stays. Test in Task 2.
- The native map lacks `exact` or `notifications`: no notice. Tests in Tasks 1 and 2.
- Every prayer alarm is off, or preferences never loaded: no notice. Test in Task 2.
- Non-Android or unsupported platform (`const AlarmDeliveryStatus()`): no notice. Test in Task 1.
- 3.2x text on a 390 x 844 screen with the notice showing: no overflow. Test in Task 3.

---

### Task 1: Alarm-critical access on `AlarmDeliveryStatus`

**Files:**
- Modify: `lib/services/prayer_alarm_service.dart:10-32`
- Test: `test/services/prayer_alarm_service_test.dart`

**Interfaces:**
- Produces: `enum AlarmAccess { notifications, exactAlarms }` in `prayer_alarm_service.dart`.
- Produces: `AlarmDeliveryStatus.checked` (`bool`, default `false`), true from `fromMap` only when `map['exact'] is bool && map['notifications'] is bool`.
- Produces: `Set<AlarmAccess> get missing` on `AlarmDeliveryStatus`: empty when `!checked`, otherwise the access whose flag is false.

- [ ] **Step 1: Write the failing tests** in a new `group('alarm-critical access', ...)`:
  - `fromMap({'exact': true, 'notifications': false})` has `checked == true` and `missing == {AlarmAccess.notifications}`.
  - `fromMap({'exact': false, 'notifications': true})` has `missing == {AlarmAccess.exactAlarms}`.
  - `fromMap({'exact': false, 'notifications': false, 'fullScreen': false, 'overlay': false})` has `missing == {AlarmAccess.notifications, AlarmAccess.exactAlarms}`.
  - `fromMap({'exact': true, 'notifications': true, 'fullScreen': false})` has `missing` empty.
  - `fromMap({'notifications': false})` has `checked == false` and `missing` empty.
  - `const AlarmDeliveryStatus()` has `checked == false` and `missing` empty.
- [ ] **Step 2: Run** `flutter test --no-pub test/services/prayer_alarm_service_test.dart`. Expected: compile failure on `AlarmAccess` / `checked`.
- [ ] **Step 3: Implement** the enum, the `checked` field (constructor parameter `this.checked = false`), and the `missing` getter. Leave `ready` and the other fields unchanged so Settings behaves as before.
- [ ] **Step 4: Run** the same test file and `flutter analyze --no-pub`. Expected: all pass, no issues.
- [ ] **Step 5: Hot reload** the emulator app and check runtime errors.

### Task 2: `HomeController` reads alarm access on refresh

**Files:**
- Modify: `lib/state/home_controller.dart` (constructor, fields, `_refresh`)
- Modify: `lib/main.dart:58-61`, `lib/screens/post_login_screen.dart:83-86` (pass the loader)
- Test: `test/state/home_controller_test.dart`

**Interfaces:**
- Consumes: `AlarmDeliveryStatus.checked`, `.missing`, `AlarmAccess` from Task 1.
- Produces: constructor parameter `Future<AlarmDeliveryStatus> Function()? loadAlarmStatus`.
- Produces: `Set<AlarmAccess> get blockedAlarmAccess`: the last complete read's `missing`, or empty when no loaded preference is enabled.

- [ ] **Step 1: Write the failing tests** in `group('alarm access', ...)`, using the in-memory database setup already in this file, `loadAlarmPreferences` returning configs, and a `loadAlarmStatus` closure whose return value the test changes between refreshes:
  - `notifications off with Fajr on blocks notifications`: status `fromMap({'exact': true, 'notifications': false})`, preferences with Fajr enabled; after `refresh()`, `blockedAlarmAccess == {AlarmAccess.notifications}`.
  - `the notice clears once access returns`: same, then switch status to both true, `refresh()` again; `blockedAlarmAccess` is empty.
  - `a failed read keeps the last known state`: first refresh with exact off, then the loader throws; after the second `refresh()`, `blockedAlarmAccess == {AlarmAccess.exactAlarms}`.
  - `an incomplete read never shows a notice`: status `fromMap({'notifications': false})`; `blockedAlarmAccess` is empty.
  - `no enabled alarm means no notice`: both off, every `PrayerAlarmConfig(enabled: false)`; `blockedAlarmAccess` is empty.
  - `no preferences loader means no notice`: `loadAlarmPreferences` null, status both off; `blockedAlarmAccess` is empty.
- [ ] **Step 2: Run** `flutter test --no-pub test/state/home_controller_test.dart`. Expected: compile failure on `loadAlarmStatus`.
- [ ] **Step 3: Implement.** Store `_missingAccess` (starts empty). In `_refresh`, after the preferences block and before `scheduler.refresh`, call the loader inside its own try/catch; assign `_missingAccess = status.missing` only when `status.checked`; ignore errors; call `notifyListeners()`. Reading before the schedule refresh keeps the notice fast on resume, since the schedule refresh may wait for location. `blockedAlarmAccess` returns empty unless `_alarmPreferences.values.any((p) => p.enabled)`.
- [ ] **Step 4: Wire the loader:** pass `loadAlarmStatus: PrayerAlarmService.instance.status` in `main.dart` and in the `PostLoginScreen` fallback controller.
- [ ] **Step 5: Run** the controller tests, `flutter test --no-pub test/home_screen_test.dart`, and `flutter analyze --no-pub`. Expected: all pass.
- [ ] **Step 6: Hot restart** the emulator app and check runtime errors.

### Task 3: `AlarmAccessNotice` on Home

**Files:**
- Create: `lib/widgets/alarm_access_notice.dart`
- Modify: `lib/screens/post_login_screen.dart` (Home column, just above `HistoryUploadNotice`)
- Test: `test/home_screen_test.dart`

**Interfaces:**
- Consumes: `HomeController.blockedAlarmAccess`, `AlarmAccess` from Tasks 1 and 2.
- Produces: `AlarmAccessNotice({required Set<AlarmAccess> missing, Future<void> Function(Set<AlarmAccess>)? fix, Future<void> Function()? onFixed, super.key})`. `fix` defaults to the platform action; `onFixed` runs after it (Home passes `_controller.refresh`).

Copy (exact):

| Missing | Body | Button |
| --- | --- | --- |
| notifications | `Prayer alarms can't ring. Notifications are off for PrayerApp.` | `Allow notifications` |
| exactAlarms | `Prayer alarms can't ring. Exact alarms are off for PrayerApp.` | `Allow exact alarms` |
| both | `Prayer alarms can't ring. Notifications and exact alarms are off for PrayerApp.` | `Review permissions` |

Default `fix`: notifications only calls `PrayerAlarmService.instance.requestNotifications()`. Exact alarms only calls `AndroidDeviceSettingsService().open(DeviceSetting.exactAlarms)`. Both pushes `AppPermissionsScreen` with a private wrapper that owns a `SettingsController`, calls `refresh()` in `initState` and on resume through `AppLifecycleListener`, and disposes both. A failed platform call shows a `SnackBar` with `Could not open Android settings.`

- [ ] **Step 1: Run the pick-flutter-library skill** for "inline warning panel with one action on Home". Use the shared widget it names. If it names none, use `PrayerPanel` with an `Icons.notifications_off_outlined` icon in `palette.accent`, matching the location error panel at `post_login_screen.dart:186-210`, with `Padding(bottom: 16)`.
- [ ] **Step 2: Write the failing widget tests**, using a `HomeController` subclass whose `blockedAlarmAccess` is overridden and whose `refresh` counts calls:
  - For each row of the copy table: the body and button text show on Home.
  - `tapping the action runs fix with the missing set and refreshes Home`: `fix` fake records its argument; after tapping, it got `{AlarmAccess.exactAlarms}` and `refreshes` went up.
  - `no notice when nothing is blocked`: `find.textContaining("Prayer alarms can't ring")` finds nothing.
  - `the notice fits 3.2x text`: 390 x 844, text scale 3.2, both missing; `tester.takeException()` is null.
- [ ] **Step 3: Run** `flutter test --no-pub test/home_screen_test.dart`. Expected: compile failure on `AlarmAccessNotice`.
- [ ] **Step 4: Implement** the widget and place it in Home as `if (_controller.blockedAlarmAccess.isNotEmpty) AlarmAccessNotice(missing: _controller.blockedAlarmAccess, onFixed: _controller.refresh)`.
- [ ] **Step 5: Run** the Home tests, `flutter test --no-pub test/ui_rehaul_layout_test.dart`, and `flutter analyze --no-pub`. Expected: all pass.
- [ ] **Step 6: Hot reload** the emulator app and check runtime errors.

### Task 4: Remove "Upcoming alarms" from the Alarms tab

**Files:**
- Modify: `lib/screens/alarms_screen.dart` (`build` lines 186-281, `_upcomingDay` 356-397, `_date` 120, `_sameDay` 122)
- Modify: `lib/widgets/alarm_settings.dart:200`
- Modify: `design-guidelines.md` (Screens, Alarms line), `../docs/testing-audit.md:78`
- Test: `test/alarm_controls_test.dart`

- [ ] **Step 1: Write the failing test** `the Alarms tab has no upcoming section`: pump `AlarmsScreen(load: load, save: save)` with queued alarms; expect `find.text('Upcoming alarms')` and `find.textContaining('queued')` to find nothing, and `find.text('NEXT ALARM')` to find one widget.
- [ ] **Step 2: Run** `flutter test --no-pub test/alarm_controls_test.dart`. Expected: the new test fails.
- [ ] **Step 3: Implement.** Delete the heading, the empty-state card, the day lists, and `_upcomingDay`, `_date`, `_sameDay`. Keep `_nextPagePanel`, `_next`, `_nextLabel`, and the `queued` list that feeds the panel. Change the layout test at line 438 to scroll to the last prayer row instead of `'Upcoming alarms'`. Change the Settings subtitle to `Next alarm, timing and ringtone for each namaz`. In `design-guidelines.md`, delete the sentence "A dated list below the controls shows the native queued alarms." In `testing-audit.md`, replace the "Home still has no alarm-permission health notice" paragraph with one line saying Home now shows a notice when notifications or exact alarms are off and a prayer alarm is on.
- [ ] **Step 4: Run** the Alarms tests, `flutter test --no-pub test/settings_screen_test.dart`, and `flutter analyze --no-pub`. Expected: all pass.
- [ ] **Step 5: Hot reload** the emulator app and check runtime errors.

### Task 5: Full check and handback

- [ ] **Step 1: Run** `flutter test --no-pub` and pass the log to the `log-reader` subagent if anything fails. Expected: all tests pass (271 before this work, plus the new ones).
- [ ] **Step 2: On the emulator**, hot restart, then turn off PrayerApp notifications in Android settings, return to the app, and confirm the notice appears and its button opens the right page. Turn notifications back on and confirm the notice disappears. Report anything not checked as unverified.
- [ ] **Step 3: Hand back** to the user for testing and ask whether to commit and push. Do not commit before that answer.
