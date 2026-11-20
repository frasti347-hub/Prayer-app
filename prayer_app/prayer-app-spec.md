# Prayer Reminder App — Technical Spec

**Platform:** Android only for now (iOS deferred). Flutter/Dart codebase.
**Sync model:** No automatic offline queue or background sync worker. Save confirmed/missed outcomes locally first, then attempt a direct Supabase write. On failure, retain the outcome, show “History wasn’t saved online” with a **Retry** action, and retry only when the user requests it. The heatmap still reads cloud records without a local merge.

---

## 1. Data Model

### Local (SQLite via `sqflite`, or `Hive` — source of truth for scheduling, must work fully offline)

**`prayer_schedule`**
| column | type | notes |
|---|---|---|
| id | INTEGER PK | |
| date | TEXT (ISO date) | |
| prayer_name | TEXT | one of: Fajr, Dhuhr, Asr, Maghrib, Isha |
| calculated_time | DATETIME | from Aladhan API or local calc |
| override_time | DATETIME, nullable | user override, if set |
| effective_time | DATETIME | `override_time ?? calculated_time` |

**`prayer_instances`** — one row per prayer per day; this is the row the alarm logic reads/writes all day
| column | type | notes |
|---|---|---|
| id | INTEGER PK | |
| schedule_id | INTEGER FK → prayer_schedule.id | |
| date | TEXT | |
| prayer_name | TEXT | |
| effective_time | DATETIME | copied from schedule at creation |
| next_alarm_at | DATETIME, nullable | initially effective_time; on delay, now + chosen duration; cleared when confirmed/missed |
| history_upload_failed | BOOLEAN, default false | marks an outcome needing user-initiated Retry; never drives automatic background retries |
| status | TEXT | `pending` \| `firing` \| `confirmed` \| `missed` |
| fire_count | INTEGER, default 0 | incremented on every ring, including delays |
| first_fired_at | DATETIME, nullable | set once, never overwritten |
| confirmed_at | DATETIME, nullable | |
| response_bucket | TEXT, nullable | `bright_green` \| `green_yellow` \| `yellow_green` \| `yellow` \| `red` \| `alarm_off` (the prayer passed with its alarm off, until answered in History) \| `self_reported` (answered "prayed" for an `alarm_off` prayer) \| null while pending |

### Cloud (Supabase / Postgres)

**`prayer_records`** — thin table, written to directly, no local staging
| column | type | notes |
|---|---|---|
| id | uuid PK | |
| user_id | uuid FK → auth.users | RLS: `user_id = auth.uid()` |
| date | date | |
| prayer_name | text | |
| confirmed_at | timestamptz, nullable | null if `response_bucket = 'red'` (missed) |
| response_bucket | text | same enum as above |
| created_at | timestamptz default now() | |

RLS: enable row-level security; policy restricts select/insert/update to rows where `user_id = auth.uid()`.

Add a unique constraint on `(user_id, date, prayer_name)` and use it as the upsert conflict target so manual retries cannot create duplicate history records.

---

## 2. Prayer sequence

Fixed daily order: `Fajr → Dhuhr → Asr → Maghrib → Isha`. "Previous prayer" for Fajr is the prior day's Isha — the missed-check (section 4) must handle this day rollover.

---

## 3. Daily scheduling flow

```
buildDailySchedule(date):
    times = fetchPrayerTimes(date, lat, lon)      # Aladhan API or local calc lib
    for each prayer in times:
        override = existing override_time for (date, prayer) if any
        effective = override ?? times[prayer]
        UPSERT prayer_schedule (date, prayer, times[prayer], override, effective)

createPrayerInstances(date):
    for each row in prayer_schedule WHERE date = date:
        if no existing prayer_instances row for (date, prayer_name):
            INSERT prayer_instances (status='pending', fire_count=0, effective_time=row.effective_time, next_alarm_at=row.effective_time)

scheduleAndroidAlarms(date):
    for each prayer_instances row WHERE date = date AND status = 'pending' AND next_alarm_at > now:
        AlarmManager.setExactAndAllowWhileIdle(next_alarm_at, pendingIntent(instance.id))
```

Run `buildDailySchedule` → `createPrayerInstances` → `scheduleAndroidAlarms` on app open and on a midnight rollover.

### 3.1 Current time source and continuous timekeeping

**Release time source:** use the phone's operating-system clock through Dart's `DateTime.now()`, exposed by `AppClock.instance.now()`. No separate time API, HTTP request, API synchronisation or persisted clock reference is required. Aladhan supplies prayer times; the phone supplies the current time. Do not use a prayer's scheduled time or the prayer schedule's date as the current time. See [Dart DateTime.now](https://api.dart.dev/dart-core/DateTime/DateTime.now.html).

- **One shared clock:** all release uses of `now` (home artwork, date rollover, confirmation timestamps, delays and alarm cutoff checks) read `AppClock`. It reads the OS clock afresh on each call rather than advancing a cached timestamp. Current time is available offline, including in background handlers and after app/phone restarts.
- **OS timekeeping:** Android maintains the phone's clock and can correct it from network/telephony sources when automatic date and time is enabled. The app reads that clock; it does not set it or require automatic time to be enabled. If the user manually sets an incorrect clock, the app's current-time decisions will also be incorrect. See [Android time detection](https://source.android.com/docs/core/connect/time).
- **UI refresh:** the home screen reads current time at startup, every minute while open and on app resume. Each check selects the appropriate sky image locally. Alarm callbacks and other time-sensitive operations read the shared clock when they execute; they must not rely on the last UI refresh.
- **Home artwork:** daytime runs from Fajr to Asr; evening runs from Asr through Maghrib, ending at Isha; night runs from Isha until the next Fajr. Use calculated prayer times, not overridden or delayed alarm times. Manual debug previews may use the sample Asr/Isha boundaries in `DebugTime` when saved times are absent; these must never apply to release builds or be saved as real prayer times.
- **Timezone:** preserve absolute times as UTC/epoch timestamps. Calculate each schedule for the calendar day in the IANA timezone of the prayer location. Show Home's current time, its selected day and its clock times in the phone's timezone, so they match the phone's own clock. Compare current time and saved prayer times as instants. Do not assume the phone's timezone matches the selected prayer location, or hardcode Pakistan's offset.
- **Alarm clock consistency:** schedule saved absolute prayer/alarm timestamps with Android's wall-clock alarm type (`RTC_WAKEUP`) so app comparisons and Android alarms use the same phone clock. On OS time/timezone changes, refresh the day's state and reconcile outstanding alarms from their saved `next_alarm_at`; preserve statuses and delay choices, and apply existing guards before changing prayer times. Reapply the missed-prayer cutoff before restoring or firing a stale alarm. Boot rescheduling remains required because Android clears alarms on restart. See [Android AlarmManager](https://developer.android.com/reference/android/app/AlarmManager).

**Implementation status:** `AppClock` reads the device clock. The home screen calculates and saves today's and tomorrow's schedules using foreground phone location, offline timezone lookup, and local prayer calculations. It refreshes every minute, on resume, and after Settings changes. Schedule dates use the saved location's IANA timezone. Home shows its day and times in the phone's timezone. Native Android alarm delivery, rolling-week offline renewal, and system time-change recovery are implemented; see the alarm implementation document for recovery limitations. `DebugTime` affects home artwork previews only and never persisted schedules. Automated schedule/permission tests pass; real-device GPS and permission verification remains required.

---

## 4. Alarm fire + missed-prayer check

```
handleAlarmFired(instanceId):                      # BroadcastReceiver entry point
    checkAndMarkPreviousMissed(instanceId)
    row = prayer_instances[instanceId]
    UPDATE row SET
        status = 'firing',
        fire_count = fire_count + 1,
        first_fired_at = COALESCE(first_fired_at, now)
    start ForegroundService (loop alarm sound)
    launch full-screen AlarmActivity(instanceId)     # only two buttons: delay options, "I'm praying"

checkAndMarkPreviousMissed(currentInstanceId):
    previous = prayer_instances row for the prayer immediately before currentInstanceId
               in the sequence (crossing to prior day's Isha if current is Fajr)
    if previous.status NOT IN ('confirmed', 'missed'):
        cancel any pending AlarmManager alarm scheduled for previous.id
        UPDATE previous SET status = 'missed', response_bucket = 'red', confirmed_at = null, next_alarm_at = null
        tryUploadHistory(previous.id)             # local outcome survives failure; see section 8.1
```

This check runs at the *start* of every `handleAlarmFired()` call, before the current prayer's own alarm logic — so a prayer only ever gets marked `missed`/red once the next prayer's time has actually arrived, never earlier.

---

## 5. User response branch

```
onDelaySelected(instanceId, minutes):
    # Delay first opens a duration chooser; this handler runs after a duration is selected.
    stop ForegroundService / audio
    due = now + minutes
    UPDATE prayer_instances SET status = 'pending', next_alarm_at = due WHERE id = instanceId
    AlarmManager.setExactAndAllowWhileIdle(due, pendingIntent(instanceId))
    # no isFollowUp flag — same repeating cycle

onImPrayingTapped(instanceId):
    stop ForegroundService / audio
    bucket = computeResponseBucket(prayer_instances[instanceId].fire_count)
    UPDATE prayer_instances SET
        status = 'confirmed',
        confirmed_at = now,
        response_bucket = bucket,
        next_alarm_at = null
    AlarmManager.set(now + 20min, pendingIntent(instanceId, isFollowUp=true))
    tryUploadHistory(instanceId)                  # upload the saved timestamp/outcome; see section 8.1

handleFollowUpFired(instanceId):        # isFollowUp = true
    play short non-looping tone
    auto-stop after N seconds
    # no delay/snooze UI, no state change (already confirmed)
```

---

## 6. Response color scale

Two independent rules — never blended:

**A. Confirmed (any `fire_count`) → green-to-yellow gradient**

```
computeResponseBucket(fireCount):
    if fireCount == 1: return 'bright_green'
    if fireCount == 2: return 'green_yellow'
    if fireCount == 3: return 'yellow_green'
    if fireCount >= 4: return 'yellow'      # caps at yellow, never orange/red
```

**B. Never confirmed before the next prayer's time → red**

Set only by `checkAndMarkPreviousMissed()` (section 4), overriding whatever `fire_count` had reached. `red` means "skipped entirely," never "answered very late."

---

## 7. Reboot handling

```
BootReceiver.onReceive():                 # ACTION_BOOT_COMPLETED
    rows = SELECT * FROM prayer_instances
           WHERE status NOT IN ('confirmed', 'missed') AND next_alarm_at IS NOT NULL
    for each row:
        if the next prayer's effective time has arrived:
            mark row missed, response_bucket = 'red', confirmed_at = null, next_alarm_at = null
            tryUploadHistory(row.id)
        else:
            due = max(now, row.next_alarm_at)      # overdue reminder rings immediately
            AlarmManager.setExactAndAllowWhileIdle(due, pendingIntent(row.id))
```

Required because Android clears all `AlarmManager` alarms on restart.

Include outstanding rows from prior dates so an Isha delay can survive midnight. Determine the next prayer across the day boundary; restore the saved delay time, never the original prayer time. Apply the same next-prayer cutoff before handling a stale/delayed alarm callback, so it cannot restart a missed prayer's cycle.

---

## 8. Heatmap read

```
loadHeatmapData(range):
    records = Supabase.select('prayer_records')
                .eq('user_id', currentUserId)
                .gte('date', range.start)
                .lte('date', range.end)
    render GridView, one cell per (date, prayer_name), colored by response_bucket
```

Reads directly from Supabase — no local merge step, since there's no offline queue to reconcile against.

### 8.1 Failed history uploads and manual Retry

Persist each confirmed/missed outcome locally before any network request. `tryUploadHistory(instanceId)` reads that saved outcome and upserts it using `(user_id, date, prayer_name)`. Set `history_upload_failed = true` before attempting the request and clear it only after success; a failure must not undo confirmation, restart the alarm, or discard the local record.

Show **“History wasn’t saved online”** with a **Retry** action for failed uploads. If the action happened in the background, show this notice on the next app open. Retry calls `tryUploadHistory()` with the original saved outcome and timestamp; it must not repeat confirmation logic or schedule another follow-up tone. Keep the notice if Retry fails, and refresh the cloud heatmap after success. Local failed-upload markers are for explicit user recovery only: no automatic retries, background worker, or offline sync queue.

---

## 9. Frontend–backend wiring: every control that touches the backend

This section exists so state management isn't left up to guesswork. It covers (a) the general pattern connecting UI files to the database/Supabase, and (b) every specific button or trigger that reads or writes backend data — not navigation buttons that just move between screens with no data involved.

### 9.1 The general pattern

The "backend" for most of this app is the local database file on the phone, not a network server — Supabase only enters the picture for the write-on-confirm and the heatmap read. Files don't talk to each other over a network; they're Dart classes that call each other's methods directly, plus one shared-state mechanism that keeps the UI in sync with the data:

- A UI file (a screen or widget) never runs SQL or a Supabase call itself. It calls a method on a shared state object — a `ChangeNotifier` subclass — via Flutter's `Provider` package (e.g. `context.read<PrayerProvider>().confirmPrayer(instanceId)`).
- That state object's method does the real work: it may call `database_helper.dart` for local reads/writes, and/or the Supabase client for cloud reads/writes.
- After a write, the state object calls `notifyListeners()`. This is what actually connects the two files — it broadcasts "something changed," it doesn't push any specific data.
- Any widget wrapped in `Consumer<PrayerProvider>` (or using `context.watch<PrayerProvider>()`) automatically re-runs its `build()` method when that broadcast fires — this is what makes a screen "live update" without anyone manually telling it to refresh.
- Inside that rebuild, a small pure function (e.g. `colorForBucket(String bucket)`) maps the stored text value (`'bright_green'`, `'yellow'`, `'red'`, etc.) to an actual `Color`. The database only ever stores the label — the UI file decides what it looks like.

**Important caveat — background vs foreground.** The `notifyListeners()` chain only works while the relevant screen and its `PrayerProvider` instance are alive in memory. When an alarm fires and gets responded to while the main app isn't running (a normal, expected case for early-morning prayers), the button tap runs through a background handler that writes directly to the database (and to Supabase, for a confirm) with no live provider to notify. In that case, the schedule/heatmap screens don't get pushed an update — they simply read fresh data the next time they're opened (in their `initState`). Foreground taps get the live, immediate update; background/killed-app taps get picked up on next screen open. Both must be handled — don't assume `notifyListeners()` alone covers alarm responses.

### 9.2 Suggested file layout

| File | Responsibility |
|---|---|
| `lib/data/database_helper.dart` | Raw SQL against the local `prayer_schedule` / `prayer_instances` tables. No knowledge of widgets. |
| `lib/state/prayer_provider.dart` | `ChangeNotifier`. Every method in sections 3–8 that isn't a background alarm handler lives here or is called from here. Owns `notifyListeners()`. |
| `lib/alarm/alarm_handler.dart` | Background entry points (`handleAlarmFired`, `onDelaySelected`, `onImPrayingTapped`, `handleFollowUpFired`, `checkAndMarkPreviousMissed`). Writes directly via `database_helper.dart` / Supabase — does not depend on `prayer_provider.dart` being alive. |
| `lib/screens/alarm_screen.dart` | Full-screen alarm UI: delay buttons, "I'm praying" button. |
| `lib/screens/schedule_screen.dart` | Shows today's five times; lets the user override one. |
| `lib/screens/heatmap_screen.dart` | Grid of colored cells. |
| `lib/screens/settings_screen.dart` | Location control (see 9.3, item 4 — flagged as not yet fully specified). |

### 9.3 Every backend-interacting control

**1. "I'm praying" button**
- Screen: `alarm_screen.dart`
- Trigger: `onPressed` → calls `onImPrayingTapped(instanceId)` directly (this button is reached via the background alarm path — see 9.1 caveat — so it does **not** go through `prayer_provider.dart`)
- Backend operation: `UPDATE prayer_instances` (status, confirmed_at, response_bucket) + `Supabase.upsert('prayer_records', ...)` — full detail in section 5
- State update: no `notifyListeners()` here; any screen showing this data reads fresh on next open
- UI result: none immediate (the alarm screen itself just closes); heatmap/schedule reflect it next time they're opened

**2. Delay option button(s)**
- Screen: `alarm_screen.dart`
- Trigger: tap **Delay**, choose a duration (e.g. 20/40/60 min), then call `onDelaySelected(instanceId, minutes)` directly, same background path as above
- Backend operation: save `status='pending'` and `next_alarm_at = now + chosen duration`, then reschedule `AlarmManager` — full detail in section 5
- State update: none — same as above
- UI result: alarm screen closes; nothing else changes on screen yet

**3. "Save" on a prayer-time override**
- Screen: `schedule_screen.dart`
- Trigger: user picks a new time for one prayer in a time picker, taps "Save" → `onPressed` calls `context.read<PrayerProvider>().setOverride(date, prayerName, newTime)`
- Backend operation (new method, add to section 3's flow):
  ```
  setOverride(date, prayerName, newTime):
      instance = prayer_instances row WHERE date = date AND prayer_name = prayerName
      if instance.status == 'pending' AND instance.fire_count == 0:
          UPDATE prayer_schedule SET override_time = newTime, effective_time = newTime
                 WHERE date = date AND prayer_name = prayerName
          UPDATE prayer_instances SET effective_time = newTime, next_alarm_at = newTime WHERE id = instance.id
          cancel existing AlarmManager alarm for instance.id
          AlarmManager.setExactAndAllowWhileIdle(newTime, pendingIntent(instance.id))
      else:
          leave the schedule, instance, and current alarm unchanged
  ```
- State update: `prayer_provider.dart` calls `notifyListeners()` after the write
- UI result: `schedule_screen.dart`'s list of today's times (in a `Consumer<PrayerProvider>`) rebuilds immediately showing the new time

**4. Location update — not yet fully specified**
- Screen: `settings_screen.dart` (placeholder name)
- Trigger: some control (button or automatic on permission grant) would call `context.read<PrayerProvider>().refreshLocation()`
- Backend operation: refresh times with new coordinates using the same guard as item 3: only `pending` prayers with `fire_count == 0` may change. A delayed prayer is also `pending`, so checking status alone is insufficient. Preserve already-fired prayers' schedule/instance times and `next_alarm_at`. Apply this guard to app-open/midnight rebuilds for existing instances too.
- State update: `notifyListeners()` → `schedule_screen.dart` rebuilds
- Open item: exact trigger (manual button vs. automatic) and copy aren't decided yet — the backend effect above is fixed, but flag this to whoever builds it rather than letting it get guessed silently

**5. App-open / midnight scheduling trigger** *(not a button — included because it touches the backend)*
- File: `main.dart` startup logic
- Calls: `buildDailySchedule()` → `createPrayerInstances()` → `scheduleAndroidAlarms()` (section 3)
- State update: `notifyListeners()` once complete, so `schedule_screen.dart` shows the day's times if already open

**6. Heatmap screen load** *(not a button — the nav button that opens this screen touches nothing; the screen's own load does)*
- File: `heatmap_screen.dart`, in `initState`
- Calls: `loadHeatmapData(range)` (section 8), reading directly from Supabase
- State update: local `setState`/provider update once data returns; no live subscription needed since this is a one-time read on open, not something that needs to react to background events

**7. Boot reschedule** *(system trigger, not a button, and never touches any screen)*
- File: `alarm/alarm_handler.dart` (`BootReceiver`)
- Calls: section 7's reschedule loop, direct database + `AlarmManager` calls only — no provider, no UI involved at all

**8. Retry history upload**
- Trigger: the user taps **Retry** beside “History wasn’t saved online.”
- Calls: provider invokes `tryUploadHistory(instanceId)` for the saved failed outcome (section 8.1), then updates the notice and reloads the heatmap after success.
- Does not change prayer status, confirmation time, delay count, or alarms.

**Note on authentication:** every Supabase write above assumes a valid `user_id` from an active session. How that session gets established (sign-in screen, anonymous auth, etc.) isn't decided yet — this needs to be resolved before item 1, 2, or 6 can actually run against Supabase, so don't let a coding agent invent a login flow silently.

---

## 10. Required Android permissions

`SCHEDULE_EXACT_ALARM`, `USE_FULL_SCREEN_INTENT`, notification permission, battery-optimization exemption prompt, `RECEIVE_BOOT_COMPLETED`.

## App-wide background requirement

After normal setup, all enabled scheduled functions must work when PrayerApp is closed or removed from Recents, without a daily app launch. Alarms, delay responses, offline schedule renewal, and enabled social-app blocking use durable state and Android background components rather than live screens or Dart timers. Interactive screens refresh when opened; saved location supports offline renewal without continuous background GPS. Existing explicit Retry for failed history uploads remains unchanged.

See the [background-operation contract](../docs/background-operation.md) for responsibilities, recovery, current implementation gaps, and physical-device acceptance checks. The blocker uses AccessibilityService events and a native accessibility overlay. Whenever a selected app is blocked, its supported media audio is paused as part of the same blocking action; notifications remain available. The Android implementation adds a Settings master switch, Instagram/X/Reddit choices, native blocking, and integrated supported-media pausing. See [device checks](../docs/social-blocker-testing.md) for acceptance testing and platform limitations.
