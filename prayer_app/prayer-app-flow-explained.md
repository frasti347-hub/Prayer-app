# Prayer Reminder App — How It Works

**Scope for this version:** Android only for now (iOS is on hold). No automatic offline sync queue. Confirmed/missed outcomes are saved locally first, then written straight to the cloud. Failed uploads retain their local outcome and offer a manual **Retry**, with no background retry worker. Local checklist entries also keep alarms working without internet once scheduled.

This document has two versions of the same explanation — a technical one and a plain-English one — laid out phase by phase so you can read them side by side.

---

## Version 1: Technical Walkthrough

### Current time — separate from prayer times

The app reads the phone's operating-system clock using `DateTime.now()`, through the shared `AppClock`. Each call reads fresh time, including offline and after app/phone restarts. There is no separate current-time API or cached server timestamp. Android manages automatic clock correction when automatic date and time is enabled. The home screen refreshes every minute and on resume; alarm handlers read current time when they execute. Prayer schedules are calculated for the prayer location's calendar day. The home screen shows the current time, the day's prayers and their clock times in the phone's own timezone, because that is the clock the user sees on the phone. Section 3.1 of [the technical spec](prayer-app-spec.md#31-current-time-source-and-continuous-timekeeping) defines OS clock handling and alarm consistency.

The phone-clock reader and debug home-time override already exist. Coordinates map to the prayer location's IANA timezone offline, and the native alarm receivers re-register alarms after a reboot, a clock change or a timezone change (`TIME_SET` and `TIMEZONE_CHANGED`). Debug preview time is ignored in release builds. References: [Dart DateTime.now](https://api.dart.dev/dart-core/DateTime/DateTime.now.html), [Android time detection](https://source.android.com/docs/core/connect/time).

### Phase 1 — Building the day's schedule

When the app starts a new day, `fetchPrayerTimes()` calls the Aladhan API (using your location) and gets back that day's five prayer times. Any manual overrides you've set are merged in, and the result is written to a local `prayer_schedule` table (date, prayer name, calculated time, override time if any). From that, `createPrayerInstances()` inserts one row per prayer into a `prayer_instances` table — this is the row that gets updated all day as that specific prayer's alarm fires, gets delayed, and eventually gets confirmed. Finally, for each of those rows, `AlarmManager.setExactAndAllowWhileIdle()` is called once per prayer time — a direct request to the phone's OS, which is why it still fires even if the app hasn't been opened in hours.

### Phase 2 — The alarm fires and branches

When one of those times arrives, `AlarmManager` fires and a `BroadcastReceiver` calls `handleAlarmFired(instanceId)`. That function updates the matching row: sets `first_fired_at` (only if it's empty — it never gets overwritten on repeats) and increments `fire_count` by one. It also starts a foreground service that loops the alarm sound, and launches a full-screen `Activity` with exactly two options — no plain dismiss button exists.

- **Delay tapped** → the user must choose a duration, then `onDelaySelected(instanceId, minutes)` stops the sound, saves `next_alarm_at = now + minutes`, and reschedules the same alarm for that saved time. The row's status goes back to `pending`, and the entire cycle above repeats the next time it rings.
- **"Okay, I'm praying" tapped** → `onImPrayingTapped(instanceId)` stops the sound and updates the row to `status = confirmed`, `confirmed_at = now`, then calls a small helper that computes a `response_bucket` (a color grade) from `fire_count` — see the color scale section below.

There's one more check built into `handleAlarmFired()`: before it does anything with the *current* prayer, it first looks at the *previous* prayer's row. If that previous row never reached `status = confirmed`, it's marked `status = missed`, `response_bucket = red`, and any alarm still pending for it (if it was mid-delay-cycle) is cancelled. Only after that cleanup does the function move on to firing the current prayer's alarm as normal.

### Phase 3 — What confirming triggers

The instant a row is marked confirmed, two things happen off that single event:

1. `AlarmManager.set()` schedules exactly one more alarm 20 minutes later, flagged as a follow-up. Its handler skips the delay UI entirely — it just plays a short tone that stops itself, no repeat, no snooze option.
2. After saving the outcome locally, the app attempts to write the confirmed record directly to Supabase — `prayer_records(user_id, date, prayer_name, confirmed_at, response_bucket)` — protected by row-level security scoped to your account. Missed outcomes use the same upload path. If uploading fails, keep the local record and show **“History wasn’t saved online”** with **Retry** (on next app open if handled in the background). Retry uploads the saved outcome and original timestamp; it never repeats confirmation or schedules another follow-up. Use a unique `(user_id, date, prayer_name)` conflict key to prevent duplicates. Persist a `history_upload_failed` marker before the request and clear it on success. There is no automatic retry queue or background worker.

Whenever the heatmap screen opens, it reads straight from that Supabase table filtered by your account and renders the grid from there.

A `BootReceiver` listens for `ACTION_BOOT_COMPLETED` and restores outstanding alarms from the saved `next_alarm_at`, including a prior day's Isha delay. Initially that field holds the prayer time; each chosen delay replaces it, and confirmation/missing clears it. If it is overdue, ring immediately unless the next prayer's effective time has arrived; in that case mark the older prayer missed and attempt its history upload. Apply that cutoff to stale/delayed callbacks too, so an old cycle cannot restart.

### Heatmap color scale (technical)

There are two separate paths that set `response_bucket`, and they never overlap:

**1. Confirmed prayers — green-to-yellow gradient.** If the prayer was confirmed at all (no matter how late), `response_bucket` is computed from `fire_count` at the moment of confirmation, sliding from bright green toward yellow the more times it rang:

| `fire_count` at confirmation | Meaning | Color |
|---|---|---|
| 1 | Confirmed on the very first ring, no delay used | Bright green |
| 2 | Delayed exactly once | Green leaning yellow |
| 3 | Delayed twice | Yellow-green |
| 4+ | Delayed three or more times | Yellow (caps here — it never turns orange or red for delays alone) |

**2. Never confirmed — red.** This is a completely separate condition, set by the missed-prayer check described in Phase 2 above, not by `fire_count`. If the next prayer's time arrives and this row is still anything other than `confirmed`, it's overwritten to `status = missed`, `response_bucket = red` — regardless of how many times it rang. Red only ever means "this prayer was skipped entirely," never "this prayer was answered very late."

This value is computed once — either inside `onImPrayingTapped()` or inside the missed-prayer check — and stored as-is, so it doesn't retroactively change after the fact.

### Phase 4 — How the screens actually find out about these changes

None of this happens over a network call between two separate programs — the "front end" and "back end" here are just different Dart files inside the same app, and what connects them is one shared state object rather than any kind of request/response.

`prayer_provider.dart` is a `ChangeNotifier`. A screen widget never runs SQL directly — it calls a method on this provider (e.g. `context.read<PrayerProvider>().setOverride(...)`), the provider does the actual `database_helper.dart` / Supabase work, and then calls `notifyListeners()`. Any widget wrapped in `Consumer<PrayerProvider>` automatically rebuilds when that fires, and inside that rebuild a small function like `colorForBucket(bucket)` turns the stored text label into an actual `Color`.

The one exception is the two alarm buttons. Since a prayer alarm can go off with the app fully closed, "I'm praying" and each delay option are reached through a background handler that calls `onImPrayingTapped()` / `onDelaySelected()` directly and writes to the database (and Supabase, for a confirm) with no live provider around to notify. Any screen showing that data just picks it up fresh the next time it's opened, rather than being pushed an update in real time.

Every control that actually touches the backend, not counting plain navigation:

- **"I'm praying" button** (`alarm_screen.dart`) → `onImPrayingTapped(instanceId)` → writes `prayer_instances` + `prayer_records` directly, background path, no live screen update
- **Delay button(s)** (`alarm_screen.dart`) → `onDelaySelected(instanceId, minutes)` → same background path
- **"Save" on a prayer-time override** (`schedule_screen.dart`) → `provider.setOverride(date, prayerName, newTime)` → updates `prayer_schedule`, and — only if that prayer hasn't fired yet — its `prayer_instances` row and `AlarmManager` alarm → `notifyListeners()` → the schedule screen updates immediately, since this one happens while the app is open
- **Location update** (`settings_screen.dart`, exact trigger not fully designed yet) → `provider.refreshLocation()` → re-runs the Phase 1 scheduling chain with the new coordinates → `notifyListeners()`
- **App open / midnight rollover** (not a button, included since it touches the backend) → runs the Phase 1 chain → `notifyListeners()`
- **Heatmap screen opening** (not a button — the nav button that gets you there touches nothing itself) → its `initState` calls `loadHeatmapData()`, a one-time Supabase read
- **Boot reschedule** (system-triggered, no screen involved at all)
- **Retry history upload** → provider uploads the saved failed record and refreshes the cloud heatmap after success; prayer state and alarms stay as they are.

**Override and location-refresh guard:** update a prayer's schedule, instance times, and alarm only when `status == 'pending' AND fire_count == 0`. Delayed prayers are also `pending`, so status alone is insufficient. Once a prayer has rung, preserve its chosen delay and schedule. Apply this guard during location refresh and daily rebuilds of existing entries as well.

One open item: every Supabase write above needs a signed-in `user_id`, and how that session gets established (sign-in screen, anonymous auth, etc.) hasn't been decided yet — worth pinning down before this gets built rather than letting a coding agent invent it.

---

## Version 2: Plain-English Walkthrough

### How the app knows what time it is

The app reads **the phone's clock** whenever it needs the current time. This works without internet and does not require a separate time service. Android keeps the phone clock up to date when automatic date and time is enabled. The app calculates when each prayer is due on the phone itself, with `adhan_dart`.

The home screen checks the clock every minute and when you return to the app, then chooses the matching sky image. Prayer scheduling uses the timezone of your prayer location and the same phone clock as Android's alarms. If you manually set the phone clock incorrectly, the app will use that incorrect time too. The manual image-preview setting remains available during development and is ignored in the released app.

### Phase 1 — Getting today's times

Every day, the app reaches out over the internet to a prayer-times service and pulls down that day's five prayer times based on your location. It shows those to you and remembers them on the phone so it doesn't need to ask again. Then, for each of the five prayers, it creates a separate tracking entry — like a checklist item, one per prayer, starting out as "not yet handled." Finally, for each of those checklist items, the app tells the phone itself to ring an alarm at that exact time — a request to the phone's operating system directly, not just something happening inside the app, which is why it still works even if you haven't opened the app in hours.

### Phase 2 — The alarm goes off, and branches

When a prayer time arrives, the alarm rings. At that moment, the app writes down the very first time it rang (only the first time — it won't overwrite this on repeats) and adds one to a running count of how many times this alarm has rung so far. It also takes over the whole screen with a locked alarm view that only shows two options — there's deliberately no plain "turn it off" button.

- **If you tap "remind me later"** — you must choose how long to wait. The app then stops the sound, saves the exact next ring time on the phone, and sets the alarm to ring again after your chosen duration. The checklist item goes back to "waiting," and this whole cycle repeats the next time it rings.
- **If you tap "okay, I'm praying"** — the app stops the sound, marks that checklist item as "confirmed," writes down the exact time, and works out a color grade for how quickly you responded — see below.

There's also a check the app does every time a new prayer's alarm is about to ring: it first looks back at the *previous* prayer. If that one never got confirmed at all — you just never tapped "I'm praying," ever — it gets marked as missed, colored red, and any leftover reminder cycle for it gets shut off. Only then does the app move on to ringing the new prayer's alarm.

### Phase 3 — What happens right after you confirm

The instant you confirm, the app saves your response on the phone and sets one more, gentler alarm for 20 minutes later — this one rings only once and turns itself off automatically, no delay button this time. It also immediately tries to send your response to your online account. If that fails, your local response is kept, and **“History wasn’t saved online”** appears with a **Retry** action, either now or when you next open the app. Retry sends the original response without duplicating the record or ringing another follow-up. Missed prayers get the same protection. Nothing retries automatically in the background.

Later, whenever you open the heatmap screen, the app pulls your history straight from that online account and colors in each day's squares based on how quickly you responded.

If your phone restarts, the app restores each outstanding alarm using its saved next ring time, including any delay you chose and an Isha delay that crosses midnight. If that time passed while the phone was off, it rings immediately. If the next prayer has already begun, the older prayer is marked missed instead.

### Heatmap color scale (plain English)

There are really two separate rules here, and they don't blend into each other:

**If you did pray, eventually** — the color just slides between green and yellow, based on how many times the alarm had to ring:

- **Confirmed the first time it rang, no delays** → bright green
- **Delayed it once** → still green, just a touch closer to yellow
- **Delayed it twice** → yellow-green
- **Delayed it three or more times** → yellow, and it stops getting worse than that

**If you never prayed at all** — meaning the next prayer's time rolled around and you still hadn't tapped "I'm praying" for the one before it — that square turns red, full stop. It doesn't matter how many times the alarm rang before that point; red only means "this one got skipped entirely," not "this one took forever." That reminder cycle also gets switched off at that point, so it won't keep ringing on top of the next prayer's alarm.

So the everyday gradient is green → yellow, and red is its own separate signal reserved only for a prayer that was truly missed.

### Phase 4 — how the screen actually finds out

The "front end" and "back end" aren't two separate programs talking to each other online — they're just different files inside the same app. What connects them is one shared object that the screens are all watching.

When something changes — say, you tap "okay, I'm praying" — the code handling that tap doesn't update the screen directly. It saves the change to storage, and then, if the app is open and something is watching, it sends out a quiet "something changed" signal. Any screen that cares about that data hears the signal and redraws itself, and while redrawing, it looks at the plain word that got saved (like "yellow") and decides what actual color to paint.

The catch: since prayers often get answered with the app completely closed, tapping "delay" or "I'm praying" usually happens through a background process that just saves the change straight to storage — there's no screen open to signal. So those two buttons don't update anything visually right away; the schedule and heatmap screens just show the new information the next time you open them.

Here's every button or moment that actually touches the stored data, leaving out anything that's just moving between pages:

- **Tapping "okay, I'm praying"** — saves your response; doesn't update any visible screen right then
- **Tapping a delay option** — same, saves and waits
- **Saving a new time for a prayer** — this one *does* update the screen right away, since it happens while you're actively using the app
- **Updating your location** (not fully designed yet) — would also update the screen right away, once it's built
- **Scheduled renewal, even with the app closed** — extends the saved offline schedule before it runs out; opening the app is an additional reconciliation opportunity
- **Opening the heatmap tab** — pulls your history fresh at that moment; the tab button itself doesn't fetch anything, only actually landing on that screen does
- **Restarting your phone** — resets the alarms behind the scenes, with no screen involved at all
- **Retrying a failed history upload** — sends the saved response again and refreshes the heatmap if it succeeds. Until then, that response may be absent from online history.

Time edits and location changes only reschedule prayers that have **never rung yet**. Once an alarm has rung, its existing reminder cycle—including your chosen delay—stays intact. Reopening the app must preserve it too.

One thing that's still an open question: sending your response to the cloud requires being signed into an account somehow, and how that works hasn't been figured out yet.

## App-wide background requirement

After normal setup, all enabled scheduled functions must work when PrayerApp is closed or removed from Recents, without a daily app launch. Alarms, delay responses, offline schedule renewal, and enabled social-app blocking use durable state and Android background components rather than live screens or Dart timers. Interactive screens refresh when opened; saved location supports offline renewal without continuous background GPS. Existing explicit Retry for failed history uploads remains unchanged.

See the [background-operation contract](../docs/background-operation.md) for responsibilities, recovery, current implementation gaps, and physical-device acceptance checks. The blocker uses AccessibilityService events and a native accessibility overlay. Whenever a selected app is blocked, its supported media audio is paused as part of the same blocking action; notifications remain available. The Android implementation adds a Settings master switch, Instagram/X/Reddit choices, native blocking, and integrated supported-media pausing. See [device checks](../docs/social-blocker-testing.md) for acceptance testing and platform limitations.
