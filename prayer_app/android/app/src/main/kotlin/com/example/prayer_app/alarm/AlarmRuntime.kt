package com.example.prayer_app.alarm

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

object AlarmRuntime {
    const val CHANNEL = "prayer_app/alarms"
    const val CHANGED = "com.example.prayer_app.ALARM_CHANGED"
    const val TEST_ID = -1L
    fun isDebug(context: Context) = context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
    fun canSchedule(context: Context) = Build.VERSION.SDK_INT < 31 ||
        context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
    fun canNotify(context: Context): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        return manager.areNotificationsEnabled() && (Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) &&
            (Build.VERSION.SDK_INT < 26 || (manager.getNotificationChannel(AlarmAudioService.CHANNEL_ID)?.importance ?: 4) > 0)
    }
    fun changed(context: Context) {
        context.sendBroadcast(Intent(CHANGED).setPackage(context.packageName))
    }

    private fun pending(context: Context, key: String, due: Long): PendingIntent =
        PendingIntent.getBroadcast(context, 0, Intent(context, PrayerAlarmReceiver::class.java)
            .setAction("prayer.alarm.FIRE").setData(Uri.parse("prayer-alarm://$key"))
            .putExtra("key", key).putExtra("due", due),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    @Synchronized
    fun reconcile(context: Context): List<Long> {
        val now = System.currentTimeMillis()
        val desired = mutableMapOf<String, Long>()
        val uploads = mutableListOf<Long>()
        AlarmStore.change(context) { rows ->
            rows.forEachIndexed { index, row ->
                val id = row.getLong("id")
                val status = row.getString("status")
                val config = PrayerAlarmPreferences.get(context, row.getString("prayer_name"))
                val end = PrayerAlarmPreferences.end(row)
                if (status == "pending" && row.getInt("fire_count") == 0) {
                    row.put("next_alarm_at", PrayerAlarmPreferences.initialDue(row, config))
                }
                if (!AlarmRules.terminal(status) && AlarmRules.expired(now, AlarmStore.cutoff(rows, index))) {
                    missed(row); uploads.add(id)
                    if (AlarmAudioService.currentId == id) AlarmAudioService.stop(context, id)
                } else if (!AlarmRules.terminal(status) && AlarmRules.expired(now, end)) {
                    row.put("next_alarm_at", JSONObject.NULL)
                    if (status == "firing") row.put("status", "pending")
                    if (AlarmAudioService.currentId == id) AlarmAudioService.stop(context, id)
                } else if (!AlarmRules.terminal(status) && config.enabled) {
                    row.longOrNull("next_alarm_at")?.takeIf { AlarmStore.cutoff(rows, index) != null }?.let { due ->
                        if (status != "firing" || AlarmAudioService.currentId != id) desired["prayer/$id"] = due
                    }
                }
                row.longOrNull("follow_up_at")?.let {
                    if (config.enabled && now - it <= 5 * 60_000 && !AlarmRules.expired(it, end)) desired["followup/$id"] = it
                    else row.put("follow_up_at", JSONObject.NULL)
                }
            }
        }
        val test = test(context)
        if (test != null && test.getString("status") == "pending" && isDebug(context))
            desired["test/-1"] = test.getLong("next_alarm_at")
        val manager = context.getSystemService(AlarmManager::class.java)
        val preferences = AlarmStore.prefs(context)
        val registered = JSONObject(preferences.getString("registered", "{}"))
        val deliveryAllowed = canSchedule(context) && canNotify(context)
        registered.keys().asSequence().toList().forEach { key ->
            if (!deliveryAllowed || desired[key] != registered.optLong(key)) manager.cancel(pending(context, key, registered.optLong(key)))
        }
        val next = JSONObject()
        var error: String? = null
        if (deliveryAllowed) {
            desired.forEach { (key, due) ->
                try {
                    if (!registered.has(key) || registered.getLong(key) != due) {
                        manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, maxOf(now + 100, due), pending(context, key, due))
                    }
                    next.put(key, due)
                } catch (_: SecurityException) { error = "Allow exact alarms in Settings." }
            }
        } else error = if (!canNotify(context)) "Allow prayer alarm notifications in Settings." else "Allow exact alarms in Settings."
        preferences.edit().putString("registered", next.toString()).putString("error", error).commit()
        changed(context)
        return uploads
    }

    fun missed(row: JSONObject) {
        row.put("status", "missed").put("response_bucket", "red")
            .put("confirmed_at", JSONObject.NULL).put("next_alarm_at", JSONObject.NULL)
            .put("follow_up_at", JSONObject.NULL).put("history_upload_failed", 1)
    }

    @Synchronized
    fun fire(context: Context, key: String, expected: Long): Pair<JSONObject?, List<Long>> {
        // A delivered one-shot is no longer registered. It may need restoration after a crash.
        val prefs = AlarmStore.prefs(context)
        val registered = JSONObject(prefs.getString("registered", "{}"))
        if (registered.optLong(key, Long.MIN_VALUE) != expected) return null to emptyList()
        registered.remove(key)
        prefs.edit().putString("registered", registered.toString()).commit()
        val uploads = mutableListOf<Long>()
        val now = System.currentTimeMillis()
        AlarmStore.change(context) { rows ->
            rows.forEachIndexed { index, row ->
                if (!AlarmRules.terminal(row.getString("status")) && AlarmRules.expired(now, AlarmStore.cutoff(rows, index))) {
                    missed(row); uploads.add(row.getLong("id"))
                }
            }
        }
        if (key.startsWith("test/")) {
            if (!isDebug(context)) return null to uploads
            val row = test(context) ?: return null to uploads
            if (!AlarmRules.mayFire(row.getString("status"), row.longOrNull("next_alarm_at"), expected, now, null)) return null to uploads
            row.put("status", "firing").put("fire_count", row.optInt("fire_count") + 1)
            saveTest(context, row)
            return row to uploads
        }
        var ringing: JSONObject? = null
        AlarmStore.change(context) { rows ->
            val index = rows.indexOfFirst { it.getLong("id") == key.substringAfter('/').toLongOrNull() }
            if (index < 0) return@change
            val row = rows[index]
            if (!PrayerAlarmPreferences.get(context, row.getString("prayer_name")).enabled) return@change
            if (key.startsWith("followup/")) {
                if (row.getString("status") == "confirmed" && row.longOrNull("follow_up_at") == expected && !AlarmRules.expired(now, PrayerAlarmPreferences.end(row))) {
                    row.put("follow_up_at", JSONObject.NULL)
                    ringing = JSONObject(row.toString()).put("followup", true)
                }
            } else if (AlarmStore.cutoff(rows, index) != null && AlarmRules.mayFire(row.getString("status"), row.longOrNull("next_alarm_at"), expected, now, PrayerAlarmPreferences.end(row))) {
                row.put("status", "firing").put("fire_count", row.getInt("fire_count") + 1)
                if (row.isNull("first_fired_at")) row.put("first_fired_at", now)
                ringing = JSONObject(row.toString())
            } else if (row.getString("status") == "firing" && row.longOrNull("next_alarm_at") == expected && !AlarmRules.expired(now, PrayerAlarmPreferences.end(row)) && AlarmAudioService.currentId != row.getLong("id")) {
                ringing = JSONObject(row.toString())
            }
        }
        return ringing to uploads
    }

    @Synchronized
    fun respond(context: Context, id: Long, minutes: Int?): List<Long> {
        if (minutes != null) require(minutes in 1..120)
        val now = System.currentTimeMillis()
        val uploads = mutableListOf<Long>()
        fun apply(row: JSONObject, cutoff: Long?) {
            if (row.getString("status") != "firing") return
            when {
                AlarmRules.expired(now, cutoff) -> { missed(row); if (id > 0) uploads.add(id) }
                minutes != null -> row.put("status", "pending").put("next_alarm_at", minOf(now + minutes * 60_000L, cutoff ?: Long.MAX_VALUE))
                else -> {
                    row.put("status", "confirmed").put("confirmed_at", now)
                        .put("response_bucket", AlarmRules.bucket(row.getInt("fire_count")))
                        .put("next_alarm_at", JSONObject.NULL).put("history_upload_failed", 1)
                    if (id > 0) { row.put("follow_up_at", now + 20 * 60_000); uploads.add(id) }
                }
            }
        }
        if (id == TEST_ID && isDebug(context)) {
            test(context)?.let { row ->
                apply(row, null)
                saveTest(context, row)
                if (row.getString("status") == "confirmed")
                    AlarmStore.writeTest(context, row.getString("date"), row.getString("prayer_name"), row.getString("response_bucket"))
            }
        } else AlarmStore.change(context) { rows ->
            val index = rows.indexOfFirst { it.getLong("id") == id }
            if (index >= 0) {
                val row = rows[index]
                // Sunrise ends Fajr delivery; history still uses the next prayer's cutoff.
                if (minutes != null && AlarmRules.expired(now, PrayerAlarmPreferences.end(row))) {
                    row.put("status", "pending").put("next_alarm_at", JSONObject.NULL)
                } else if (minutes != null) apply(row, PrayerAlarmPreferences.end(row)?.minus(1_000))
                else apply(row, AlarmStore.cutoff(rows, index))
            }
        }
        changed(context)
        return uploads
    }

    fun test(context: Context): JSONObject? = AlarmStore.prefs(context).getString("test", null)?.let { JSONObject(it) }

    fun prayerFor(context: Context, id: Long): String? = if (id == TEST_ID) test(context)?.optString("prayer_name") else
        AlarmStore.change(context) { rows -> rows.firstOrNull { it.getLong("id") == id }?.getString("prayer_name") }

    fun overview(context: Context): Map<String, Any> {
        val registered = JSONObject(AlarmStore.prefs(context).getString("registered", "{}"))
        val now = System.currentTimeMillis()
        val upcoming = AlarmStore.change(context) { rows -> rows.flatMap { row ->
            val id = row.getLong("id")
            val prayer = row.getString("prayer_name")
            val config = PrayerAlarmPreferences.get(context, prayer)
            val result = mutableListOf<Map<String, Any?>>()
            val due = row.longOrNull("next_alarm_at")
            if (!AlarmRules.terminal(row.getString("status")) && due != null &&
                !AlarmRules.expired(now, PrayerAlarmPreferences.end(row)) && row.longOrNull("cutoff") != null) {
                result.add(mapOf("id" to id, "prayer" to prayer, "date" to row.getString("date"),
                    "due" to due, "prayerTime" to row.getLong("effective_time"), "end" to PrayerAlarmPreferences.end(row),
                    "sunrise" to row.longOrNull("alarm_end_at"), "snoozed" to (row.getInt("fire_count") > 0),
                    "kind" to "prayer", "scheduled" to registered.has("prayer/$id"),
                    "adjusted" to (row.getInt("fire_count") == 0 && due != row.getLong("effective_time") + config.offset * 60_000L)))
            }
            row.longOrNull("follow_up_at")?.takeIf { registered.has("followup/$id") }?.let { due ->
                result.add(mapOf("id" to id, "prayer" to prayer, "date" to row.getString("date"), "due" to due,
                    "prayerTime" to row.getLong("effective_time"), "kind" to "followup", "scheduled" to true))
            }
            result
        }.sortedBy { (it["due"] as Long) } }
        return mapOf("preferences" to AlarmRules.prayers.map { PrayerAlarmPreferences.get(context, it).asMap(it) },
            "upcoming" to upcoming)
    }
    private fun saveTest(context: Context, row: JSONObject) {
        check(AlarmStore.prefs(context).edit().putString("test", row.toString()).commit())
    }
    fun scheduleTest(context: Context, prayer: String, date: String, seconds: Int) {
        check(isDebug(context)); require(prayer in AlarmRules.prayers); require(seconds in 5..60)
        check(AlarmAudioService.currentId == null || AlarmAudioService.currentId == TEST_ID) {
            "An active prayer alarm must be handled before starting a test alarm"
        }
        AlarmAudioService.stop(context, TEST_ID)
        saveTest(context, JSONObject().put("id", TEST_ID).put("prayer_name", prayer).put("date", date)
            .put("status", "pending").put("fire_count", 0).put("next_alarm_at", System.currentTimeMillis() + seconds * 1000))
        reconcile(context)
    }
    fun cancelTest(context: Context) {
        check(isDebug(context)); AlarmStore.prefs(context).edit().remove("test").commit()
        AlarmAudioService.stop(context, TEST_ID); reconcile(context)
    }
}
