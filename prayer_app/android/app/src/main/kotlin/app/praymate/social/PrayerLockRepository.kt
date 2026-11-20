package app.praymate.social

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import app.praymate.alarm.AlarmAccount
import app.praymate.alarm.AlarmStore
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

data class PrayerLockState(val prayer: String? = null, val blocked: Boolean = false,
    val boundary: Long? = null, val problem: String? = null, val transient: Boolean = false)

object PrayerLockRepository {
    private val prayers = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")
    private fun unknown() = PrayerLockState(problem = "Refresh your prayer schedule in Praymate.")
    fun read(context: Context, now: Long = System.currentTimeMillis()): PrayerLockState {
        // Signed out, no alarm rings and no prayer can be answered, so nothing may stay locked.
        // Signing in or out commits through AlarmStore.change, which reads this again.
        if (!AlarmAccount.signedIn(context)) return PrayerLockState()
        if (!AlarmStore.unlocked(context)) return PrayerLockState(problem = "Unlock your device to read the prayer schedule.")
        val file = context.getDatabasePath("prayer_app.db")
        if (!file.exists()) return unknown()
        return try {
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                db.rawQuery("PRAGMA busy_timeout=250", null).use { it.moveToFirst() }
                val zone = db.rawQuery("SELECT time_zone FROM prayer_calculation_settings LIMIT 1", null).use {
                    if (!it.moveToFirst()) return unknown()
                    it.getString(0)
                }
                if (zone !in TimeZone.getAvailableIDs()) return unknown()
                val timezone = TimeZone.getTimeZone(zone)
                val calendar = Calendar.getInstance(timezone).apply { timeInMillis = now }
                val format = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = timezone }
                calendar.add(Calendar.DATE, -1)
                val yesterday = format.format(calendar.time)
                calendar.add(Calendar.DATE, 2)
                val tomorrow = format.format(calendar.time)
                data class Row(val date: String, val prayer: String, val at: Long, val status: String?,
                    val sunrise: Long?)
                val rows = mutableListOf<Row>()
                // Alarm overrides change reminders, never the actual prayer window.
                db.rawQuery("""SELECT s.date,s.prayer_name,s.calculated_time,i.status,s.sunrise_time FROM prayer_schedule s
                    LEFT JOIN prayer_instances i ON i.date=s.date AND i.prayer_name=s.prayer_name
                    WHERE s.date BETWEEN ? AND ? ORDER BY s.calculated_time""", arrayOf(yesterday, tomorrow)).use {
                    while (it.moveToNext()) rows.add(Row(it.getString(0), it.getString(1), it.getLong(2),
                        if (it.isNull(3)) null else it.getString(3),
                        if (it.isNull(4)) null else it.getLong(4)))
                }
                val index = rows.indexOfLast { it.at <= now }
                val current = rows.getOrNull(index) ?: return unknown()
                val next = rows.getOrNull(index + 1) ?: return unknown()
                val prayerIndex = prayers.indexOf(current.prayer)
                // A missing intermediate prayer must never extend a stale blocking interval.
                if (prayerIndex < 0 || next.prayer != prayers[(prayerIndex + 1) % prayers.size] ||
                    current.status !in listOf("pending", "firing", "missed", "confirmed", "completed") ||
                    next.at <= current.at || next.at - current.at > 24 * 60 * 60_000L) return unknown()
                val expectedDate = if (current.prayer == "Isha") {
                    val parsed = format.parse(current.date) ?: return unknown()
                    Calendar.getInstance(timezone).apply { time = parsed; add(Calendar.DATE, 1) }.let { format.format(it.time) }
                } else current.date
                if (next.date != expectedDate) return unknown()
                // Isha uses the following date's Fajr as its end, including
                // after midnight. Only Fajr has the earlier sunrise cutoff.
                val end = if (current.prayer == "Fajr") {
                    val sunrise = current.sunrise ?: return unknown()
                    if (sunrise <= current.at || sunrise >= next.at) return unknown()
                    sunrise
                } else next.at
                // Sunrise ends Fajr even when it was missed. Keep the next start
                // scheduled so blocking resumes for an unconfirmed Dhuhr.
                if (now >= end) return PrayerLockState(boundary = next.at)
                PrayerLockState(current.prayer, current.status !in listOf("confirmed", "completed"), end)
            }
        } catch (_: Exception) {
            PrayerLockState(problem = "Prayer data is temporarily unavailable. Blocking is paused.", transient = true)
        }
    }
}
