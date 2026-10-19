package com.example.prayer_app.alarm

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
    override fun onCreate(arguments: Bundle?) { super.onCreate(arguments); start() }
    override fun onStart() {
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
                    next_alarm_at INTEGER, status TEXT DEFAULT 'pending', fire_count INTEGER DEFAULT 0,
                    first_fired_at INTEGER, confirmed_at INTEGER, response_bucket TEXT,
                    follow_up_at INTEGER, history_upload_failed INTEGER DEFAULT 0, history_user_id TEXT)""")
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
            check(confirmed.getLong("follow_up_at") >= now + 1_190_000)
            check(confirmed.getInt("history_upload_failed") == 1)
            AlarmRuntime.respond(isolated, id, null)
            check(row(id).getLong("follow_up_at") == confirmed.getLong("follow_up_at")) { "Confirmation duplicated follow-up" }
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
            AlarmRuntime.respond(isolated, id, now + 7_200_000)
            check(row(id).getLong("next_alarm_at") == now + 3_599_000) { "Snooze passed sunrise" }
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
            check(ReminderChoices.at(midnight, 0, 10, utc) == instant(2026, 10, 20, 0, 10))
            check(ReminderChoices.at(midnight, 23, 55, utc) == null) { "An unchanged picker accepted a default delay" }
            check(ReminderChoices.at(midnight, 23, 50, utc) == null)
            check(ReminderChoices.at(midnight, 3, 0, utc) == null)
            check(!ReminderChoices.valid(midnight, 0)) { "A missing reminder time was accepted" }
            check(!ReminderChoices.valid(midnight, midnight))
            check(ReminderChoices.valid(midnight, midnight + 60_000))
            count++
            val helsinki = java.util.TimeZone.getTimeZone("Europe/Helsinki")
            val beforeGap = instant(2026, 3, 29, 0, 50)
            check(ReminderChoices.at(beforeGap, 3, 10, helsinki) == null)
            check(ReminderChoices.at(beforeGap, 4, 10, helsinki) == instant(2026, 3, 29, 1, 10))
            val newYork = java.util.TimeZone.getTimeZone("America/New_York")
            check(ReminderChoices.at(instant(2026, 11, 1, 5, 50), 1, 20, newYork) == instant(2026, 11, 1, 6, 20))
            count++
            AlarmStore.prefs(isolated).edit().putInt("snooze", 37).putString("config/Fajr",
                JSONObject().put("enabled", true).put("offset", 23).put("snooze", 7).toString()).commit()
            PrayerAlarmPreferences.removeLegacyDefaults(isolated)
            check(!AlarmStore.prefs(isolated).contains("snooze"))
            check(!JSONObject(AlarmStore.prefs(isolated).getString("config/Fajr", "{}")).has("snooze"))
            check(PrayerAlarmPreferences.get(isolated, "Fajr").offset == 23) { "Removing defaults changed the prayer offset" }
            count++
            results.putString("stream", "\n$count native alarm integration checks passed.\n")
            resultCode = Activity.RESULT_OK
        } catch (error: Throwable) {
            results.putString("stream", "\nNative alarm check failed after $count checks: ${error.stackTraceToString()}\n")
        } finally {
            try {
                if (file.exists()) database().use { it.execSQL("UPDATE prayer_instances SET status='confirmed', next_alarm_at=NULL, follow_up_at=NULL") }
                AlarmRuntime.reconcile(isolated)
                AlarmStore.prefs(isolated).edit().clear().commit()
                file.delete()
            } catch (_: Exception) { }
        }
        finish(resultCode, results)
    }
}
