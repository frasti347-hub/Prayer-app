package app.praymate.alarm

import android.app.Activity
import android.app.Instrumentation
import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.database.sqlite.SQLiteDatabase
import android.os.Bundle
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Runs against a disposable database and preferences, never the account database. */
class AlarmInstrumentation : Instrumentation() {
    private var socialOnly = false
    private var widgetsOnly = false
    private var previewAfterChecks = false
    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        previewAfterChecks = arguments?.getString("previewAfterChecks") == "true"
        socialOnly = arguments?.getString("socialOnly") == "true"
        widgetsOnly = arguments?.getString("widgetsOnly") == "true"
        start()
    }
    private fun widgetChecks() =
        app.praymate.widget.WidgetChecks.run(targetContext, File(targetContext.cacheDir, "widget-pictures"))

    override fun onStart() {
        if (widgetsOnly) {
            val result = Bundle()
            val passed = runCatching { widgetChecks() }
            result.putString("stream", passed.fold({ "Widget checks passed: $it" }, { android.util.Log.getStackTraceString(it) }))
            finish(if (passed.isSuccess) Activity.RESULT_OK else Activity.RESULT_CANCELED, result)
            return
        }
        if (socialOnly) {
            val result = Bundle()
            try {
                val checks = app.praymate.social.SocialBlockerChecks.run(targetContext) +
                    app.praymate.social.SocialBlockerReleaseCheck.run(this)
                result.putString("stream", "Social blocker checks passed: $checks")
                finish(Activity.RESULT_OK, result)
            } catch (error: Throwable) {
                result.putString("stream", android.util.Log.getStackTraceString(error))
                finish(Activity.RESULT_CANCELED, result)
            }
            return
        }
        val results = Bundle()
        var count = 0
        val base = targetContext
        val file = File(base.cacheDir, "alarm-instrumentation.db")
        val isolated = object : ContextWrapper(base) {
            override fun getDatabasePath(name: String) = file
            override fun createDeviceProtectedStorageContext(): Context = this
            override fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
                base.getSharedPreferences("alarm-instrumentation-$name", mode)
        }
        // A prior interrupted test run may have left an older fixture schema.
        // Cancel only this runner's reserved alarm IDs, then start clean.
        for (id in 910001L..910003L) for (kind in listOf("prayer", "followup")) {
            val pending = android.app.PendingIntent.getBroadcast(isolated, 0,
                android.content.Intent(isolated, PrayerAlarmReceiver::class.java).setAction("prayer.alarm.FIRE")
                    .setData(android.net.Uri.parse("prayer-alarm://$kind/$id")),
                android.app.PendingIntent.FLAG_NO_CREATE or android.app.PendingIntent.FLAG_IMMUTABLE)
            if (pending != null) isolated.getSystemService(android.app.AlarmManager::class.java).cancel(pending)
        }
        AlarmStore.prefs(isolated).edit().clear().commit()
        file.delete()
        var resultCode = Activity.RESULT_CANCELED
        fun database() = SQLiteDatabase.openOrCreateDatabase(file, null)
        fun reset(vararg rows: Triple<Long, String, Long>) {
            // Cancel any alarms registered by the previous case before clearing its state.
            if (file.exists()) {
                database().use { it.execSQL("UPDATE prayer_instances SET status='confirmed', next_alarm_at=NULL, follow_up_at=NULL") }
                AlarmRuntime.reconcile(isolated)
            }
            AlarmStore.prefs(isolated).edit().clear().commit()
            file.delete()
            database().use { db ->
                db.execSQL("""CREATE TABLE prayer_instances (
                    id INTEGER PRIMARY KEY, date TEXT, prayer_name TEXT, effective_time INTEGER,
                    next_alarm_at INTEGER, status TEXT DEFAULT 'pending', fire_count INTEGER DEFAULT 0, delay_count INTEGER NOT NULL DEFAULT 0,
                    first_fired_at INTEGER, confirmed_at INTEGER, response_bucket TEXT,
                    follow_up_at INTEGER, history_upload_failed INTEGER DEFAULT 0, history_user_id TEXT)""")
                db.version = 6
                db.execSQL("CREATE TABLE prayer_schedule (date TEXT, prayer_name TEXT, effective_time INTEGER, sunrise_time INTEGER)")
                rows.forEach { (id, prayer, due) ->
                    val date = if (prayer == "Isha") "2026-10-18" else "2026-10-19"
                    db.execSQL("INSERT INTO prayer_instances(id,date,prayer_name,effective_time,next_alarm_at) VALUES(?,?,?,?,?)", arrayOf<Any>(id, date, prayer, due, due))
                    db.execSQL("INSERT INTO prayer_schedule(date,prayer_name,effective_time) VALUES(?,?,?)", arrayOf<Any>(date, prayer, due))
                }
            }
        }
        fun row(id: Long): JSONObject = AlarmStore.change(isolated) { rows -> JSONObject(rows.first { it.getLong("id") == id }.toString()) }
        fun register(id: Long, due: Long) {
            AlarmStore.prefs(isolated).edit().putString("registered", JSONObject().put("prayer/$id", due).toString()).commit()
        }
        try {
            val now = System.currentTimeMillis()
            val id = 910001L
            AlarmAccount.sync(isolated, "instrumentation-user")

            // Signed out, no prayer alarm is registered or rings.
            reset(Triple(id, "Fajr", now + 3_600_000), Triple(id + 1, "Dhuhr", now + 7_200_000))
            check(AlarmAccount.sync(isolated, null)) { "Signing out was not reported as a change" }
            AlarmRuntime.reconcile(isolated)
            check(JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).length() == 0) {
                "A signed-out device registered a prayer alarm"
            }
            register(id, now - 1000)
            database().use { it.execSQL("UPDATE prayer_instances SET next_alarm_at=? WHERE id=?", arrayOf(now - 1000, id)) }
            check(AlarmRuntime.fire(isolated, "prayer/$id", now - 1000).first == null) { "A prayer alarm rang while signed out" }
            check(AlarmAccount.sync(isolated, "instrumentation-user")) { "Signing in was not reported as a change" }
            check(!AlarmAccount.sync(isolated, "instrumentation-user")) { "An unchanged account was reported as a change" }
            AlarmRuntime.reconcile(isolated)
            check(JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).optLong("prayer/$id") == now + 3_600_000) {
                "Signing in did not register prayer alarms"
            }
            count++

            reset(Triple(id, "Fajr", now - 1000), Triple(id + 1, "Dhuhr", now + 3_600_000))
            register(id, now - 1000)
            check(AlarmRuntime.fire(isolated, "prayer/$id", now - 2000).first == null) { "Stale timestamp fired" }
            check(AlarmRuntime.fire(isolated, "prayer/$id", now - 1000).first != null) { "Valid alarm did not fire" }
            check(AlarmRuntime.fire(isolated, "prayer/$id", now - 1000).first == null) { "Duplicate alarm fired" }
            check(row(id).getInt("fire_count") == 1)
            count++

            val firstFired = row(id).getLong("first_fired_at")
            val chosenReminder = now + 600_000
            AlarmRuntime.respond(isolated, id, chosenReminder)
            check(row(id).getString("status") == "pending")
            check(row(id).getLong("next_alarm_at") == chosenReminder) { "The explicitly chosen reminder time changed" }
            check(row(id).getInt("delay_count") == 1)
            AlarmRuntime.respond(isolated, id, chosenReminder)
            check(row(id).getInt("delay_count") == 1) { "A duplicate response counted twice" }
            check(row(id).getLong("first_fired_at") == firstFired)
            val snoozed = row(id).getLong("next_alarm_at")
            AlarmRuntime.reconcile(isolated)
            check(JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).getLong("prayer/$id") == snoozed) {
                "Restoration replaced the user's saved snooze time"
            }
            val again = System.currentTimeMillis() - 1000
            database().use { it.execSQL("UPDATE prayer_instances SET next_alarm_at=? WHERE id=?", arrayOf(again, id)) }
            register(id, again)
            check(AlarmRuntime.fire(isolated, "prayer/$id", again).first != null)
            AlarmRuntime.respond(isolated, id, null)
            val confirmed = row(id)
            check(confirmed.getString("response_bucket") == "green_yellow")
            check(confirmed.isNull("next_alarm_at"))
            check(confirmed.isNull("follow_up_at")) { "Confirmation scheduled an unwanted alarm" }
            check(confirmed.getInt("history_upload_failed") == 1)
            AlarmRuntime.respond(isolated, id, null)
            check(row(id).isNull("follow_up_at")) { "Confirmation duplicated follow-up" }
            count++

            reset(Triple(id, "Isha", now - 7_200_000), Triple(id + 1, "Fajr", now - 1000), Triple(id + 2, "Dhuhr", now + 3_600_000))
            register(id + 1, now - 1000)
            val fired = AlarmRuntime.fire(isolated, "prayer/${id + 1}", now - 1000)
            check(fired.first != null)
            check(fired.second == listOf(id))
            check(row(id).getString("status") == "missed")
            check(row(id).getString("response_bucket") == "red")
            check(row(id).isNull("next_alarm_at"))
            count++

            // A prayer whose alarm was off and never rang is unknown, not missed.
            reset(Triple(id, "Isha", now - 7_200_000), Triple(id + 1, "Fajr", now - 1000), Triple(id + 2, "Dhuhr", now + 3_600_000))
            AlarmStore.prefs(isolated).edit().putString("config/Isha", JSONObject().put("enabled", false).toString()).commit()
            AlarmRuntime.reconcile(isolated)
            check(row(id).getString("status") == "missed") { "An expired alarm-off prayer stayed open" }
            check(row(id).getString("response_bucket") == "alarm_off") { "An alarm-off prayer was recorded as missed" }
            check(row(id).isNull("confirmed_at") && row(id).getInt("history_upload_failed") == 1)
            count++

            // A force stop removes the alarm and its PendingIntent but not the saved registration.
            reset(Triple(id, "Fajr", now + 3_600_000), Triple(id + 1, "Dhuhr", now + 7_200_000))
            AlarmRuntime.reconcile(isolated)
            val due = JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).getLong("prayer/$id")
            fun fireIntent() = android.app.PendingIntent.getBroadcast(isolated, 0,
                android.content.Intent(isolated, PrayerAlarmReceiver::class.java).setAction("prayer.alarm.FIRE")
                    .setData(android.net.Uri.parse("prayer-alarm://prayer/$id")),
                android.app.PendingIntent.FLAG_NO_CREATE or android.app.PendingIntent.FLAG_IMMUTABLE)
            fireIntent()?.let { isolated.getSystemService(android.app.AlarmManager::class.java).cancel(it); it.cancel() }
            check(fireIntent() == null) { "The simulated force stop left the PendingIntent" }
            AlarmRuntime.reconcile(isolated)
            check(fireIntent() != null) { "Reconcile trusted a registration a force stop had removed" }
            check(JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).getLong("prayer/$id") == due)
            count++

            // A delivery that threw is registered again with a growing delay.
            check(AlarmRuntime.retryDelay(0) == 30_000L && AlarmRuntime.retryDelay(1) == 60_000L)
            check(AlarmRuntime.retryDelay(3) == 240_000L && AlarmRuntime.retryDelay(9) == 300_000L)
            AlarmStore.prefs(isolated).edit().putString("registered", "{}").commit()
            check(AlarmRuntime.retryDelivery(isolated, "prayer/$id", due))
            check(JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).getLong("prayer/$id") == due) {
                "A retried delivery must keep its original due time"
            }
            check(JSONObject(AlarmStore.prefs(isolated).getString("retries", "{}")).getInt("prayer/$id") == 1)
            AlarmRuntime.deliverySucceeded(isolated, "prayer/$id")
            check(!JSONObject(AlarmStore.prefs(isolated).getString("retries", "{}")).has("prayer/$id"))
            check(!AlarmRuntime.retryDelivery(isolated, "", due)) { "A delivery without a key was retried" }
            count++

            // The next prayer may be an old, already-confirmed row excluded
            // from the active working set. Its cutoff must still be used.
            reset(Triple(id, "Isha", now - 4 * 86_400_000L), Triple(id + 1, "Fajr", now - 3 * 86_400_000L), Triple(id + 2, "Dhuhr", now + 3_600_000))
            database().use {
                it.execSQL("UPDATE prayer_instances SET date='2026-10-15' WHERE id=?", arrayOf(id))
                it.execSQL("UPDATE prayer_schedule SET date='2026-10-15' WHERE prayer_name='Isha'")
                it.execSQL("UPDATE prayer_instances SET date='2026-10-16', status='confirmed', next_alarm_at=NULL WHERE id=?", arrayOf(id + 1))
                it.execSQL("UPDATE prayer_schedule SET date='2026-10-16' WHERE prayer_name='Fajr'")
            }
            AlarmRuntime.reconcile(isolated)
            val oldStatus = database().use { db ->
                db.rawQuery("SELECT status FROM prayer_instances WHERE id=?", arrayOf(id.toString())).use {
                    check(it.moveToFirst()); it.getString(0)
                }
            }
            check(oldStatus == "missed") { "An old Isha was restored past its saved next-prayer cutoff" }
            count++

            reset(Triple(id, "Fajr", now + 3_600_000), Triple(id + 1, "Dhuhr", now + 7_200_000))
            AlarmRuntime.reconcile(isolated)
            val before = AlarmStore.prefs(isolated).getString("registered", "{}")
            check(JSONObject(before).length() == 1) { "Expected one alarm with a known cutoff" }
            AlarmRuntime.reconcile(isolated)
            check(AlarmStore.prefs(isolated).getString("registered", "{}") == before) { "Refresh duplicated alarm registrations" }
            AlarmStore.prefs(isolated).edit().putString("registered", "{}").commit()
            AlarmRuntime.reconcile(isolated)
            check(AlarmStore.prefs(isolated).getString("registered", "{}") == before) { "Boot restoration changed alarm identity" }
            count++

            val projection = JSONArray(AlarmStore.prefs(isolated).getString("rows", "[]"))
            val recovered = projection.getJSONObject(0)
            recovered.put("status", "confirmed").put("fire_count", 1).put("confirmed_at", now)
                .put("response_bucket", "bright_green").put("next_alarm_at", JSONObject.NULL)
                .put("history_upload_failed", 1).put("dirty", true)
            AlarmStore.prefs(isolated).edit().putString("rows", projection.toString()).putBoolean("dirty", true).commit()
            check(row(id).getString("status") == "confirmed") { "Before-unlock response was lost" }
            check(row(id).getLong("confirmed_at") == now)
            check(!AlarmStore.prefs(isolated).getBoolean("dirty", true))
            count++

            check(AlarmRules.bucket(1) == "bright_green" && AlarmRules.bucket(2) == "green_yellow")
            check(AlarmRules.bucket(3) == "yellow_green" && AlarmRules.bucket(20) == "yellow")
            check(!AlarmRules.mayFire("confirmed", now, now, now, now + 1))
            check(!AlarmRules.mayFire("pending", now, now, now, now))
            count++
            check(NotificationPermissionPolicy.shouldRequest(36, false, false, false))
            check(!NotificationPermissionPolicy.shouldRequest(36, false, true, false))
            check(!NotificationPermissionPolicy.shouldRequest(36, true, false, true))
            check(!NotificationPermissionPolicy.shouldRequest(32, false, false, false))
            count++

            reset(Triple(id, "Fajr", now + 600_000), Triple(id + 1, "Dhuhr", now + 14_400_000))
            database().use { it.execSQL("UPDATE prayer_schedule SET sunrise_time=? WHERE prayer_name='Fajr'", arrayOf(now + 3_600_000)) }
            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(offset=10))
            AlarmRuntime.reconcile(isolated)
            check(row(id).getLong("next_alarm_at") == now + 1_200_000) { "Relative delay was not applied" }
            check(row(id).getLong("effective_time") == now + 600_000) { "Alarm offset changed prayer time" }
            check(!PrayerAlarmPreferences.get(isolated, "Fajr").asMap("Fajr").containsKey("snooze"))
            // Simulate recalculation on another day. The offset must follow the new prayer time.
            database().use { it.execSQL("UPDATE prayer_instances SET effective_time=? WHERE id=?", arrayOf(now + 300_000, id)) }
            AlarmRuntime.reconcile(isolated)
            check(row(id).getLong("next_alarm_at") == now + 900_000) { "Offset stayed at an old clock time" }
            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(offset=-10))
            AlarmRuntime.reconcile(isolated)
            check(row(id).getLong("next_alarm_at") == now - 300_000) { "Early reminder was not applied" }
            count++

            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(offset=23))
            AlarmRuntime.reconcile(isolated)
            val customDue = row(id).getLong("next_alarm_at")
            database().use { it.execSQL("UPDATE prayer_instances SET effective_time=effective_time+60000 WHERE id=?", arrayOf(id)) }
            AlarmRuntime.reconcile(isolated)
            check(row(id).getLong("next_alarm_at") == customDue + 60_000) { "Custom alarm did not follow a one-minute prayer shift" }
            check(PrayerAlarmPreferences.get(isolated, "Fajr").offset == 23) { "Custom offset did not persist" }
            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(offset=-15))
            AlarmRuntime.reconcile(isolated)
            check(row(id).getLong("next_alarm_at") == row(id).getLong("effective_time") - 900_000) { "Negative custom offset was not applied" }
            count++

            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(offset=120))
            AlarmRuntime.reconcile(isolated)
            check(row(id).getLong("next_alarm_at") == now + 3_540_000) { "Long Fajr delay passed sunrise" }
            val projectionWithSunrise = JSONArray(AlarmStore.prefs(isolated).getString("rows", "[]"))
            check(projectionWithSunrise.getJSONObject(0).getLong("alarm_end_at") == now + 3_600_000) { "Direct Boot lost sunrise" }
            count++

            val originalDue = row(id).getLong("next_alarm_at")
            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(enabled=false, offset=120))
            AlarmRuntime.reconcile(isolated)
            check(!JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).has("prayer/$id")) { "Disabled alarm remained registered" }
            register(id, originalDue)
            check(AlarmRuntime.fire(isolated, "prayer/$id", originalDue).first == null) { "Disabled alarm callback fired" }
            count++

            val savedSnooze = now + 120_000
            database().use { it.execSQL("UPDATE prayer_instances SET fire_count=2, next_alarm_at=? WHERE id=?", arrayOf(savedSnooze, id)) }
            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(offset=20))
            AlarmRuntime.reconcile(isolated)
            check(row(id).getLong("next_alarm_at") == savedSnooze) { "Editing an offset overwrote an active snooze" }
            database().use { it.execSQL("UPDATE prayer_instances SET status='firing' WHERE id=?", arrayOf(id)) }
            check(runCatching { AlarmRuntime.respond(isolated, id, now + 7_200_000) }.isFailure)
            check(row(id).getLong("next_alarm_at") == savedSnooze) { "An invalid delay changed the alarm time" }
            check(row(id).getInt("delay_count") == 0) { "An invalid delay consumed a count" }
            count++

            val sounds = PrayerAlarmPreferences.ringtones(isolated)
            check(sounds.first()["uri"] == "")
            val sound = sounds.last().getValue("uri")
            PrayerAlarmPreferences.save(isolated, "Fajr", PrayerAlarmPreference(ringtone=sound))
            check(PrayerAlarmPreferences.get(isolated, "Fajr").ringtone == sound) { "Ringtone did not persist" }
            check(PrayerAlarmPreferences.get(isolated, "Dhuhr").ringtone.isEmpty()) { "Ringtone leaked to another prayer" }
            count++

            reset(Triple(id, "Fajr", now - 7_200_000), Triple(id + 1, "Dhuhr", now + 7_200_000))
            database().use { it.execSQL("UPDATE prayer_schedule SET sunrise_time=? WHERE prayer_name='Fajr'", arrayOf(now - 3_600_000)) }
            AlarmRuntime.reconcile(isolated)
            check(row(id).isNull("next_alarm_at")) { "Fajr remained armed after sunrise" }
            check(row(id).getString("status") == "pending") { "Sunrise changed the existing history cutoff" }
            register(id, now - 7_200_000)
            check(AlarmRuntime.fire(isolated, "prayer/$id", now - 7_200_000).first == null) { "A late Fajr callback rang after sunrise" }
            count++
            val utc = java.util.TimeZone.getTimeZone("UTC")
            fun instant(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int = 0): Long =
                java.util.Calendar.getInstance(utc).apply { clear(); set(year, month - 1, day, hour, minute, second) }.timeInMillis
            val midnight = instant(2026, 10, 19, 23, 55, 30)
            check(ReminderChoices.afterMinutes(midnight, 15) == instant(2026, 10, 20, 0, 10, 30))
            check(ReminderChoices.afterMinutes(midnight, 0) == null) { "An unchanged picker accepted a default delay" }
            check(ReminderChoices.afterMinutes(midnight, -1) == null)
            check(ReminderChoices.afterMinutes(midnight, 121) == null)
            check(ReminderChoices.afterMinutes(midnight, 120) == midnight + ReminderChoices.MAX_DELAY)
            check(ReminderChoices.afterMinutes(Long.MAX_VALUE, 1) == null)
            check(!ReminderChoices.valid(midnight, 0)) { "A missing reminder time was accepted" }
            check(!ReminderChoices.valid(midnight, midnight))
            check(ReminderChoices.valid(midnight, midnight + 60_000))
            count++
            val beforeGap = instant(2026, 3, 29, 0, 50)
            check(ReminderChoices.afterMinutes(beforeGap, 20) == instant(2026, 3, 29, 1, 10))
            check(ReminderChoices.afterMinutes(instant(2026, 11, 1, 5, 50), 30) == instant(2026, 11, 1, 6, 20))
            count++
            AlarmStore.prefs(isolated).edit().putInt("snooze", 37).putString("config/Fajr",
                JSONObject().put("enabled", true).put("offset", 23).put("snooze", 7).toString()).commit()
            PrayerAlarmPreferences.removeLegacyDefaults(isolated)
            check(!AlarmStore.prefs(isolated).contains("snooze"))
            check(!JSONObject(AlarmStore.prefs(isolated).getString("config/Fajr", "{}")).has("snooze"))
            check(PrayerAlarmPreferences.get(isolated, "Fajr").offset == 23) { "Removing defaults changed the prayer offset" }
            count++
            reset(Triple(id, "Fajr", now - 1_000), Triple(id + 1, "Dhuhr", now + 3_600_000))
            database().use { it.execSQL("UPDATE prayer_instances SET status='firing',fire_count=99 WHERE id=?", arrayOf(id)) }
            for (delay in 1..3) {
                val chosen = System.currentTimeMillis() + 120_000
                AlarmRuntime.respond(isolated, id, chosen)
                check(row(id).getInt("delay_count") == delay) { "An accepted delay did not increment exactly once" }
                check(JSONObject(AlarmStore.prefs(isolated).getString("registered", "{}")).getLong("prayer/$id") == chosen)
                AlarmRuntime.respond(isolated, id, chosen)
                check(row(id).getInt("delay_count") == delay)
                database().use { it.execSQL("UPDATE prayer_instances SET status='firing' WHERE id=?", arrayOf(id)) }
            }
            AlarmRuntime.respond(isolated, id, null)
            check(row(id).getString("response_bucket") == "yellow") { "History color did not use the delay counter" }
            check(row(id).isNull("follow_up_at"))
            count++
            val testDue = System.currentTimeMillis() + 3_600_000
            AlarmRuntime.scheduleDebugAlarm(isolated, testDue)
            check(AlarmRuntime.test(isolated)!!.getLong("next_alarm_at") == testDue) { "Test alarm changed the selected time" }
            check(AlarmRuntime.debugAlarmStatus(isolated)["scheduled"] == true) { "Test alarm was not registered" }
            val replacementDue = testDue + 60_000
            AlarmRuntime.scheduleDebugAlarm(isolated, replacementDue)
            check(AlarmRuntime.fire(isolated, "test/-1", testDue).first == null) { "Replaced test alarm still fired" }
            check(AlarmRuntime.test(isolated)!!.getLong("next_alarm_at") == replacementDue)
            check(runCatching { AlarmRuntime.scheduleDebugAlarm(isolated, 0) }.isFailure)
            check(AlarmRuntime.test(isolated)!!.getLong("next_alarm_at") == replacementDue) { "Invalid time overwrote the test alarm" }
            count++
            val standalone = AlarmRuntime.test(isolated)!!.put("status", "firing").put("fire_count", 1)
            AlarmStore.prefs(isolated).edit().putString("test", standalone.toString()).commit()
            // There is deliberately no test-history table in this fixture: a standalone
            // alarm confirmation must not attempt to record a prayer or test-prayer result.
            AlarmRuntime.respond(isolated, AlarmRuntime.TEST_ID, null)
            check(AlarmRuntime.test(isolated)!!.getString("status") == "confirmed")
            AlarmRuntime.cancelTest(isolated)
            check(AlarmRuntime.test(isolated) == null)
            check(AlarmRuntime.debugAlarmStatus(isolated)["scheduled"] == false)
            count++
            check(!AlarmRuntime.claimTestDelivery(isolated, standalone)) { "A cancelled delivery was accepted" }
            AlarmRuntime.scheduleDebugAlarm(isolated, replacementDue)
            val newer = AlarmRuntime.test(isolated)!!.put("status", "firing")
            AlarmStore.prefs(isolated).edit().putString("test", newer.toString()).commit()
            check(!AlarmRuntime.claimTestDelivery(isolated, standalone)) { "An old alarm session replaced a new one" }
            check(AlarmRuntime.claimTestDelivery(isolated, newer)) { "A current delivery was rejected" }
            AlarmAudioService.currentId = null
            count++
            val beforeRecovery = AlarmRuntime.test(isolated)!!
            AlarmRuntime.reconcile(isolated)
            val recoveredTest = AlarmRuntime.fire(isolated, "test/-1", beforeRecovery.getLong("next_alarm_at")).first
            check(recoveredTest != null) { "A ringing test alarm was not restored after process death" }
            check(recoveredTest.getInt("fire_count") == beforeRecovery.getInt("fire_count"))
            check(AlarmStore.delays(recoveredTest) == AlarmStore.delays(beforeRecovery)) { "Restoration consumed a delay" }
            count++
            val previousSession = recoveredTest.getString("session")
            AlarmRuntime.ringDebugAlarm(isolated)
            val restarted = AlarmRuntime.test(isolated)!!
            check(restarted.getString("session") != previousSession)
            check(restarted.getInt("fire_count") == 0 && AlarmStore.delays(restarted) == 0)
            check(restarted.getLong("next_alarm_at") - System.currentTimeMillis() in 1..1_000)
            check(!AlarmRuntime.claimTestDelivery(isolated, recoveredTest)) { "Restart accepted the previous test delivery" }
            restarted.put("status", "firing").put("fire_count", 1)
            AlarmStore.prefs(isolated).edit().putString("test", restarted.toString()).commit()
            check(runCatching { AlarmRuntime.respond(isolated, AlarmRuntime.TEST_ID, null, testSession = previousSession) }.isFailure)
            check(AlarmRuntime.test(isolated)!!.getString("status") == "firing") { "An old response completed the restarted test" }
            val delayStartedAt = System.currentTimeMillis()
            val minutesDue = ReminderChoices.afterMinutes(delayStartedAt, 23)!!
            AlarmRuntime.respond(isolated, AlarmRuntime.TEST_ID, minutesDue, delayStartedAt, restarted.getString("session"))
            check(AlarmRuntime.test(isolated)!!.getLong("next_alarm_at") == delayStartedAt + 23 * 60_000)
            check(AlarmRuntime.test(isolated)!!.getInt("delay_count") == 1)
            AlarmRuntime.ringDebugAlarm(isolated)
            check(AlarmRuntime.test(isolated)!!.getString("session") != restarted.getString("session")) { "A delayed test could not be restarted" }
            count++
            try {
                AlarmAudioService.currentId = id
                val beforeBlockedRestart = AlarmRuntime.test(isolated)!!.toString()
                check(runCatching { AlarmRuntime.ringDebugAlarm(isolated) }.isFailure)
                check(AlarmRuntime.test(isolated)!!.toString() == beforeBlockedRestart) { "A real prayer allowed test replacement" }
                check(!AlarmRuntime.claimTestDelivery(isolated, newer)) { "Test delivery interrupted a real prayer alarm" }
                check(AlarmAudioService.currentId == id)
                val dueNow = System.currentTimeMillis() - 1_000
                newer.put("status", "pending").put("next_alarm_at", dueNow)
                AlarmStore.prefs(isolated).edit().putString("test", newer.toString())
                    .putString("registered", JSONObject().put("test/-1", dueNow).toString()).commit()
                check(AlarmRuntime.fire(isolated, "test/-1", dueNow).first == null) { "A test fired over an active prayer" }
                check(AlarmRuntime.test(isolated)!!.getString("status") == "cancelled")
                check(AlarmAudioService.currentId == id)
            } finally {
                AlarmAudioService.currentId = null
                AlarmRuntime.cancelTest(isolated)
            }
            count++
            lateinit var playback: AlarmPlayback
            val recoverySound = File(base.cacheDir, "alarm-instrumentation.wav")
            fun onMain(action: () -> Unit) {
                var failure: Throwable? = null
                runOnMainSync { try { action() } catch (error: Throwable) { failure = error } }
                failure?.let { throw it }
            }
            fun awaitPlayback(message: String) {
                val deadline = android.os.SystemClock.elapsedRealtime() + 15_000
                var playing = false
                do {
                    Thread.sleep(100)
                    onMain { playing = playback.isPlaying }
                } while (!playing && android.os.SystemClock.elapsedRealtime() < deadline)
                check(playing) { message }
            }
            try {
                onMain {
                    playback = AlarmPlayback(base, android.net.Uri.parse("content://missing.alarm.test/deleted-sound"))
                    playback.start()
                }
                check(playback.isPlaying) { "An unavailable selected ringtone left the alarm silent" }
                count++
                onMain { playback.stop() }
                val samples = 8_000
                val wav = java.nio.ByteBuffer.allocate(44 + samples * 2).order(java.nio.ByteOrder.LITTLE_ENDIAN)
                wav.put("RIFF".toByteArray()).putInt(36 + samples * 2).put("WAVEfmt ".toByteArray())
                    .putInt(16).putShort(1).putShort(1).putInt(samples).putInt(samples * 2)
                    .putShort(2).putShort(16).put("data".toByteArray()).putInt(samples * 2)
                repeat(samples) { wav.putShort((kotlin.math.sin(2 * Math.PI * 880 * it / samples) * 10_000).toInt().toShort()) }
                recoverySound.writeBytes(wav.array())
                onMain {
                    playback = AlarmPlayback(base, android.net.Uri.fromFile(recoverySound))
                    playback.start()
                }
                val playerField = AlarmPlayback::class.java.getDeclaredField("player").apply { isAccessible = true }
                onMain {
                    val player = playerField.get(playback) as? android.media.MediaPlayer
                    check(player != null) { "The test WAV did not start a media player" }
                    player.pause()
                }
                awaitPlayback("Playback did not recover from an unexpected pause")
                count++
                onMain { (playerField.get(playback) as android.media.MediaPlayer).reset() }
                awaitPlayback("Playback did not recreate a failed media player")
                count++
            } finally {
                onMain { playback.stop() }
                recoverySound.delete()
            }
            check(!playback.isActive && !playback.isPlaying) { "Playback continued after explicit stop" }
            Thread.sleep(2_500)
            check(!playback.isPlaying) { "A queued recovery callback restarted a stopped alarm" }
            count++
            count += widgetChecks()
            results.putString("stream", "\n$count native alarm integration checks passed.\n")
            resultCode = Activity.RESULT_OK
        } catch (error: Throwable) {
            results.putString("stream", "\nNative alarm check failed after $count checks: ${error.stackTraceToString()}\n")
        } finally {
            try {
                AlarmRuntime.cancelTest(isolated)
                if (file.exists()) database().use { it.execSQL("UPDATE prayer_instances SET status='confirmed', next_alarm_at=NULL, follow_up_at=NULL") }
                AlarmRuntime.reconcile(isolated)
                AlarmStore.prefs(isolated).edit().clear().commit()
                file.delete()
            } catch (_: Exception) { }
        }
        if (resultCode == Activity.RESULT_OK && previewAfterChecks) {
            // Use only in a disposable Android user: opens the actual ringing UI
            // without needing an account or changing anyone's prayer schedule.
            AlarmRuntime.scheduleDebugAlarm(base, System.currentTimeMillis() + 10_000, openPreview = true)
            results.putString("stream", results.getString("stream") + "Interactive test alarm scheduled in 10 seconds.\n")
        }
        finish(resultCode, results)
    }
}
