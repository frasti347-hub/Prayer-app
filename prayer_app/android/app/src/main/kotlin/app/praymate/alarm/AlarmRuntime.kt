package app.praymate.alarm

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
    const val CHANGED = "app.praymate.ALARM_CHANGED"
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
        app.praymate.widget.PrayerWidgets.refresh(context)
    }

    private fun fireIntent(context: Context, key: String, due: Long) =
        Intent(context, PrayerAlarmReceiver::class.java)
            .setAction("prayer.alarm.FIRE").setData(Uri.parse("prayer-alarm://$key"))
            .putExtra("key", key).putExtra("due", due)

    private fun pending(context: Context, key: String, due: Long): PendingIntent =
        PendingIntent.getBroadcast(context, 0, fireIntent(context, key, due),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    // A force stop cancels the package's alarms and PendingIntents without any
    // broadcast, so the saved registration alone cannot prove an alarm is set.
    private fun stillRegistered(context: Context, key: String, due: Long) =
        PendingIntent.getBroadcast(context, 0, fireIntent(context, key, due),
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE) != null

    @Synchronized
    fun reconcile(context: Context): List<Long> {
        val now = System.currentTimeMillis()
        val desired = mutableMapOf<String, Long>()
        val uploads = mutableListOf<Long>()
        val signedIn = AlarmAccount.signedIn(context)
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
                    expire(context, row); uploads.add(id)
                    if (AlarmAudioService.currentId == id) AlarmAudioService.stop(context, id)
                } else if (!AlarmRules.terminal(status) && AlarmRules.expired(now, end)) {
                    row.put("next_alarm_at", JSONObject.NULL)
                    if (status == "firing") row.put("status", "pending")
                    if (AlarmAudioService.currentId == id) AlarmAudioService.stop(context, id)
                } else if (!signedIn) {
                    // Signed out: nothing rings. A ringing alarm stops for good,
                    // so signing back in does not start it again.
                    if (status == "firing") row.put("status", "pending").put("next_alarm_at", JSONObject.NULL)
                    if (AlarmAudioService.currentId == id) AlarmAudioService.stop(context, id)
                } else if (!AlarmRules.terminal(status) && config.enabled) {
                    row.longOrNull("next_alarm_at")?.takeIf { AlarmStore.cutoff(rows, index) != null }?.let { due ->
                        if (status != "firing" || AlarmAudioService.currentId != id) desired["prayer/$id"] = due
                    }
                }
                // Confirmation completes the chain, including legacy follow-ups.
                row.put("follow_up_at", JSONObject.NULL)
            }
        }
        val test = test(context)
        if (test != null && isDebug(context) && (test.getString("status") == "pending" ||
                (test.getString("status") == "firing" && AlarmAudioService.currentId != TEST_ID)))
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
                    if (!registered.has(key) || registered.getLong(key) != due || !stillRegistered(context, key, due)) {
                        manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, maxOf(now + 100, due), pending(context, key, due))
                    }
                    next.put(key, due)
                } catch (_: SecurityException) { error = "Allow exact alarms in Settings." }
            }
        } else error = if (!canNotify(context)) "Allow prayer alarm notifications in Settings." else "Allow exact alarms in Settings."
        val retries = JSONObject(preferences.getString("retries", "{}"))
        retries.keys().asSequence().toList().forEach { if (!next.has(it)) retries.remove(it) }
        preferences.edit().putString("registered", next.toString()).putString("error", error)
            .putString("retries", retries.toString()).commit()
        changed(context)
        return uploads
    }

    private const val MAX_DELIVERY_RETRIES = 10

    /** Backoff for a delivery that threw: 30 s, 1, 2, 4 min, then every 5 min. */
    fun retryDelay(attempt: Int): Long = minOf(30_000L shl minOf(attempt, 4), 5 * 60_000L)

    /**
     * A delivery that threw (busy database, blocked service start) already
     * dropped its registration. Register it again later under the same due
     * time, so fire() still accepts it and its re-entrancy checks still hold.
     */
    @Synchronized
    fun retryDelivery(context: Context, key: String, due: Long): Boolean {
        if (key.isEmpty()) return false
        val prefs = AlarmStore.prefs(context)
        val retries = JSONObject(prefs.getString("retries", "{}"))
        val attempt = retries.optInt(key, 0)
        if (attempt >= MAX_DELIVERY_RETRIES || !canSchedule(context)) return false
        val at = System.currentTimeMillis() + retryDelay(attempt)
        context.getSystemService(AlarmManager::class.java)
            .setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(context, key, due))
        val registered = JSONObject(prefs.getString("registered", "{}")).put(key, due)
        return prefs.edit().putString("registered", registered.toString())
            .putString("retries", retries.put(key, attempt + 1).toString()).commit()
    }

    fun deliverySucceeded(context: Context, key: String) {
        val prefs = AlarmStore.prefs(context)
        val retries = JSONObject(prefs.getString("retries", "{}"))
        if (retries.has(key)) { retries.remove(key); prefs.edit().putString("retries", retries.toString()).commit() }
    }

    /**
     * A prayer whose alarm was turned off and never rang is not known to be
     * missed. It keeps the terminal 'missed' status, so no alarm logic changes,
     * with the 'alarm_off' outcome the user answers later in History.
     */
    fun expire(context: Context, row: JSONObject) {
        val enabled = PrayerAlarmPreferences.get(context, row.getString("prayer_name")).enabled
        missed(row)
        if (!enabled && row.optInt("fire_count") == 0) row.put("response_bucket", "alarm_off")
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
                    expire(context, row); uploads.add(row.getLong("id"))
                }
            }
        }
        if (key.startsWith("test/")) {
            if (!isDebug(context)) return null to uploads
            val row = test(context) ?: return null to uploads
            val recovering = row.getString("status") == "firing" && row.longOrNull("next_alarm_at") == expected &&
                AlarmAudioService.currentId != TEST_ID
            if (!recovering && !AlarmRules.mayFire(row.getString("status"), row.longOrNull("next_alarm_at"), expected, now, null)) return null to uploads
            if (AlarmAudioService.currentId != null && AlarmAudioService.currentId != TEST_ID) {
                saveTest(context, row.put("status", "cancelled").put("next_alarm_at", JSONObject.NULL))
                changed(context)
                return null to uploads
            }
            row.put("status", "firing")
            if (!recovering) row.put("fire_count", row.optInt("fire_count") + 1)
            saveTest(context, row)
            return row to uploads
        }
        var ringing: JSONObject? = null
        if (!AlarmAccount.signedIn(context)) return null to uploads
        AlarmStore.change(context) { rows ->
            val index = rows.indexOfFirst { it.getLong("id") == key.substringAfter('/').toLongOrNull() }
            if (index < 0) return@change
            val row = rows[index]
            if (!PrayerAlarmPreferences.get(context, row.getString("prayer_name")).enabled) return@change
            if (key.startsWith("followup/")) return@change
            if (AlarmStore.cutoff(rows, index) != null && AlarmRules.mayFire(row.getString("status"), row.longOrNull("next_alarm_at"), expected, now, PrayerAlarmPreferences.end(row))) {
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
    fun respond(context: Context, id: Long, remindAt: Long?, requestedAt: Long = System.currentTimeMillis(), testSession: String? = null): List<Long> {
        if (remindAt != null) require(ReminderChoices.valid(requestedAt, remindAt))
        val now = System.currentTimeMillis()
        val uploads = mutableListOf<Long>()
        fun apply(row: JSONObject, cutoff: Long?) {
            if (row.getString("status") != "firing") return
            when {
                AlarmRules.expired(now, cutoff) -> { missed(row); if (id > 0) uploads.add(id) }
                remindAt != null -> {
                    require(cutoff == null || remindAt < cutoff) { "Choose a time before this prayer's window ends." }
                    check(canSchedule(context) && canNotify(context)) { "Allow notifications and exact alarms before delaying." }
                    val key = if (id == TEST_ID) "test/-1" else "prayer/$id"
                    // Register first: failed scheduling must not silence the current alarm
                    // or consume a delay. Audio stops only after this response is saved.
                    context.getSystemService(AlarmManager::class.java).setExactAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP, maxOf(now + 100, remindAt), pending(context, key, remindAt))
                    val prefs = AlarmStore.prefs(context)
                    val registered = JSONObject(prefs.getString("registered", "{}"))
                    check(prefs.edit().putString("registered", registered.put(key, remindAt).toString()).commit())
                    row.put("delay_count", AlarmStore.delays(row) + 1)
                        .put("status", "pending").put("next_alarm_at", remindAt)
                }
                else -> {
                    row.put("status", "confirmed").put("confirmed_at", now)
                        .put("response_bucket", AlarmRules.bucket(AlarmStore.delays(row) + 1))
                        .put("next_alarm_at", JSONObject.NULL).put("history_upload_failed", 1)
                    row.put("follow_up_at", JSONObject.NULL)
                    if (id > 0) uploads.add(id)
                }
            }
        }
        if (id == TEST_ID && isDebug(context)) {
            test(context)?.let { row ->
                check(testSession == null || row.optString("session") == testSession) { "This test alarm has been restarted." }
                apply(row, null)
                saveTest(context, row)
                if (row.getString("status") == "confirmed" && !row.optBoolean("standalone"))
                    AlarmStore.writeTest(context, row.getString("date"), row.getString("prayer_name"), row.getString("response_bucket"))
            }
        } else AlarmStore.change(context) { rows ->
            val index = rows.indexOfFirst { it.getLong("id") == id }
            if (index >= 0) {
                val row = rows[index]
                // Sunrise ends Fajr delivery; history still uses the next prayer's cutoff.
                if (remindAt != null && AlarmRules.expired(now, PrayerAlarmPreferences.end(row))) {
                    row.put("status", "pending").put("next_alarm_at", JSONObject.NULL)
                } else if (remindAt != null) apply(row, PrayerAlarmPreferences.end(row))
                else apply(row, AlarmStore.cutoff(rows, index))
            }
        }
        changed(context)
        return uploads
    }

    /**
     * Logs a queued prayer from the Alarms tab before its alarm rings, such as
     * after a delay. It saves what "I'm praying" would save at the next ring,
     * and the caller's reconcile then cancels the queued alarm.
     */
    @Synchronized
    fun prayNow(context: Context, id: Long): List<Long> {
        check(AlarmAudioService.currentId != id) { "This alarm is ringing. Answer it on the alarm screen." }
        val now = System.currentTimeMillis()
        AlarmStore.change(context) { rows ->
            val index = rows.indexOfFirst { it.getLong("id") == id }
            check(index >= 0) { "This alarm is no longer queued." }
            val row = rows[index]
            val prayer = row.getString("prayer_name")
            check(!AlarmRules.terminal(row.getString("status"))) { "$prayer is already logged." }
            check(!AlarmRules.expired(now, AlarmStore.cutoff(rows, index))) { "The time for $prayer has ended." }
            check(now >= row.getLong("effective_time")) { "The time for $prayer has not started yet." }
            row.put("status", "confirmed").put("confirmed_at", now)
                .put("response_bucket", AlarmRules.bucket(AlarmStore.delays(row) + 1))
                .put("next_alarm_at", JSONObject.NULL).put("follow_up_at", JSONObject.NULL)
                .put("history_upload_failed", 1)
        }
        changed(context)
        return listOf(id)
    }

    fun test(context: Context): JSONObject? = AlarmStore.prefs(context).getString("test", null)?.let { JSONObject(it) }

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
    fun debugAlarmStatus(context: Context): Map<String, Any?> {
        check(isDebug(context))
        val row = test(context)
        val registered = JSONObject(AlarmStore.prefs(context).getString("registered", "{}"))
        return mapOf("status" to (row?.optString("status") ?: "off"),
            "due" to row?.longOrNull("next_alarm_at"),
            "active" to (row != null && row.optString("status") in listOf("pending", "firing") && row.optInt("fire_count") > 0),
            "delays" to (row?.let { AlarmStore.delays(it) } ?: 0),
            "scheduled" to registered.has("test/-1"),
            "error" to if (!canNotify(context)) "Allow notifications in Settings to ring test alarms."
                else if (!canSchedule(context)) "Allow exact alarms in Settings to ring test alarms."
                else if (Build.VERSION.SDK_INT >= 34 && !context.getSystemService(NotificationManager::class.java).canUseFullScreenIntent())
                    "Allow full-screen alarms in Settings to show the ringing screen over the lock screen." else null)
    }

    /** Claims delivery under the same lock as cancellation and replacement. */
    @Synchronized
    fun claimTestDelivery(context: Context, delivered: JSONObject): Boolean {
        if (!isDebug(context)) return false
        val saved = test(context) ?: return false
        if (saved.optString("status") != "firing" ||
            saved.optString("session") != delivered.optString("session") ||
            saved.longOrNull("next_alarm_at") != delivered.longOrNull("next_alarm_at")) return false
        if (AlarmAudioService.currentId != null && AlarmAudioService.currentId != TEST_ID) {
            saveTest(context, saved.put("status", "cancelled").put("next_alarm_at", JSONObject.NULL))
            changed(context)
            return false
        }
        AlarmAudioService.currentId = TEST_ID
        return true
    }

    @Synchronized
    fun ringDebugAlarm(context: Context) {
        scheduleDebugAlarm(context, System.currentTimeMillis() + 1_000, openPreview = true, restartTest = true)
    }

    @Synchronized
    fun scheduleDebugAlarm(context: Context, at: Long, openPreview: Boolean = false, restartTest: Boolean = false) {
        check(isDebug(context))
        val now = System.currentTimeMillis()
        require(at > now && at - now <= 26 * 3_600_000L) { "Choose a future time within the next day." }
        check(canSchedule(context) && canNotify(context)) { "Allow notifications and exact alarms in Settings first." }
        check(AlarmAudioService.currentId == null || AlarmAudioService.currentId == TEST_ID) {
            "Respond to the active prayer alarm before starting a test alarm."
        }
        // Only the explicit debug Ring now command can restart an active test chain.
        if (!restartTest) checkTestCanBeReplaced(context)
        AlarmAudioService.stop(context, TEST_ID)
        val date = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date(at))
        saveTest(context, JSONObject().put("id", TEST_ID).put("prayer_name", "Fajr").put("date", date)
            .put("session", java.util.UUID.randomUUID().toString())
            .put("open_preview", openPreview)
            .put("standalone", true).put("status", "pending").put("fire_count", 0).put("delay_count", 0).put("next_alarm_at", at))
        reconcile(context)
    }
    @Synchronized
    fun scheduleTest(context: Context, prayer: String, date: String, seconds: Int) {
        check(isDebug(context)); require(prayer in AlarmRules.prayers); require(seconds in 5..60)
        check(AlarmAudioService.currentId == null || AlarmAudioService.currentId == TEST_ID) {
            "An active prayer alarm must be handled before starting a test alarm"
        }
        checkTestCanBeReplaced(context)
        AlarmAudioService.stop(context, TEST_ID)
        saveTest(context, JSONObject().put("id", TEST_ID).put("prayer_name", prayer).put("date", date)
            .put("session", java.util.UUID.randomUUID().toString())
            .put("status", "pending").put("fire_count", 0).put("delay_count", 0).put("next_alarm_at", System.currentTimeMillis() + seconds * 1000))
        reconcile(context)
    }
    @Synchronized
    fun cancelTest(context: Context) {
        check(isDebug(context)); AlarmStore.prefs(context).edit().remove("test").commit()
        AlarmAudioService.stop(context, TEST_ID); reconcile(context)
    }

    fun checkTestCanBeReplaced(context: Context) {
        val row = test(context) ?: return
        check(row.optInt("fire_count") == 0 || row.optString("status") !in listOf("pending", "firing")) {
            "Use I'm praying or choose a reminder on the active alarm screen."
        }
    }
}
