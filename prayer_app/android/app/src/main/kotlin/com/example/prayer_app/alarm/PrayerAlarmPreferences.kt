package com.example.prayer_app.alarm

import android.content.Context
import android.media.AudioAttributes
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import org.json.JSONObject

data class PrayerAlarmPreference(
    val enabled: Boolean = true,
    val offset: Int = 0,
    val ringtone: String = "",
    val ringtoneName: String = "Default alarm sound"
) {
    fun asMap(prayer: String) = mapOf("prayer" to prayer, "enabled" to enabled,
        "offset" to offset, "ringtone" to ringtone, "ringtoneName" to ringtoneName)
}

/** Device-protected preferences are available to the alarm before first unlock. */
object PrayerAlarmPreferences {
    fun get(context: Context, prayer: String): PrayerAlarmPreference {
        val prefs = AlarmStore.prefs(context)
        val row = JSONObject(prefs.getString("config/$prayer", "{}"))
        return PrayerAlarmPreference(row.optBoolean("enabled", true), row.optInt("offset", 0),
            row.optString("ringtone", ""),
            row.optString("ringtoneName", "Default alarm sound"))
    }

    fun save(context: Context, prayer: String, value: PrayerAlarmPreference) {
        require(prayer in AlarmRules.prayers)
        require(value.offset in -120..120)
        val previous = get(context, prayer)
        check(value.enabled || AlarmStore.change(context) { rows -> rows.none {
            it.getString("prayer_name") == prayer && it.getInt("fire_count") > 0 && !AlarmRules.terminal(it.getString("status"))
        } }) { "Respond to the ringing alarm before disabling this prayer." }
        val selected = if (value.ringtone.isEmpty()) null else ringtones(context).firstOrNull { it["uri"] == value.ringtone }
        require(value.ringtone.isEmpty() || selected != null || value.ringtone == previous.ringtone) {
            "This sound is no longer available. Choose another ringtone."
        }
        val title = if (value.ringtone.isEmpty()) "Default alarm sound" else selected?.getValue("name") ?: previous.ringtoneName
        check(AlarmStore.prefs(context).edit().putString("config/$prayer", JSONObject()
            .put("enabled", value.enabled).put("offset", value.offset)
            .put("ringtone", value.ringtone).put("ringtoneName", title).toString()).commit())
        if (!value.enabled) {
            AlarmStore.change(context) { rows -> rows.filter { it.getString("prayer_name") == prayer }.forEach {
                if (it.getString("status") == "firing") it.put("status", "pending")
                if (AlarmAudioService.currentId == it.getLong("id")) AlarmAudioService.stop(context, it.getLong("id"))
            } }
        }
    }

    fun removeLegacyDefaults(context: Context) {
        val prefs = AlarmStore.prefs(context)
        if (prefs.getBoolean("explicit_reminder_choice_v1", false)) return
        val edit = prefs.edit().remove("snooze")
        AlarmRules.prayers.forEach { prayer ->
            prefs.getString("config/$prayer", null)?.let { raw ->
                val value = JSONObject(raw)
                if (value.has("snooze")) {
                    value.remove("snooze")
                    edit.putString("config/$prayer", value.toString())
                }
            }
        }
        check(edit.putBoolean("explicit_reminder_choice_v1", true).commit())
    }

    fun end(row: JSONObject): Long? = listOfNotNull(row.longOrNull("cutoff"), row.longOrNull("alarm_end_at")).minOrNull()
    fun initialDue(row: JSONObject, preference: PrayerAlarmPreference): Long {
        val prayer = row.getLong("effective_time")
        val requested = prayer + preference.offset * 60_000L
        return minOf(requested, end(row)?.let { maxOf(prayer, it - 60_000L) } ?: Long.MAX_VALUE)
    }

    fun ringtones(context: Context): List<Map<String, String>> {
        val result = mutableListOf(mapOf("uri" to "", "name" to "Default alarm sound"))
        val manager = RingtoneManager(context).apply { setType(RingtoneManager.TYPE_ALARM) }
        manager.cursor.use { cursor ->
            while (cursor.moveToNext()) result.add(mapOf("uri" to manager.getRingtoneUri(cursor.position).toString(),
                "name" to cursor.getString(RingtoneManager.TITLE_COLUMN_INDEX)))
        }
        return result.distinctBy { it["uri"] }
    }

    fun sound(context: Context, prayer: String): Uri = get(context, prayer).ringtone.takeIf { it.isNotEmpty() }
        ?.let { Uri.parse(it) } ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)

    private var preview: Ringtone? = null
    private val handler = Handler(Looper.getMainLooper())
    private val stopPreview = Runnable { stopPreview() }
    @Synchronized fun stopPreview() {
        handler.removeCallbacks(stopPreview); preview?.stop(); preview = null
    }
    @Synchronized fun preview(context: Context, uri: String) {
        stopPreview()
        check(AlarmAudioService.currentId == null) { "Respond to the active alarm before previewing sounds." }
        require(ringtones(context).any { it["uri"] == uri })
        preview = RingtoneManager.getRingtone(context, if (uri.isEmpty())
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM) else Uri.parse(uri)).apply {
            audioAttributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
            play()
        }
        handler.postDelayed(stopPreview, 8_000)
    }
}
