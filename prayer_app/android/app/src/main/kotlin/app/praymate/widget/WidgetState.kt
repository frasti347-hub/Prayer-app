package app.praymate.widget

import app.praymate.alarm.AlarmRules
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

enum class Sky { DAWN, DAY, EVENING, NIGHT }

enum class Mark { PRAYED, MISSED, UNANSWERED, UPCOMING }

/** One saved prayer, joined with its outcome. */
data class SavedPrayer(
    val date: String,
    val name: String,
    val time: Long,
    val sunrise: Long? = null,
    val status: String = "pending",
    val bucket: String? = null,
    val owner: String? = null,
)

/** [mark] is null while signed out, when no outcome belongs to anyone. */
data class WidgetPrayer(val name: String, val time: Long?, val mark: Mark?)

/** What the widgets show at one moment, and when that next changes. */
sealed interface WidgetState {
    /** [expired] tells saved times that ran out from times never calculated. */
    data class NoTimes(val expired: Boolean) : WidgetState

    data class Times(
        val next: SavedPrayer,
        val sky: Sky,
        val today: List<WidgetPrayer>,
        val changesAt: Long,
    ) : WidgetState {
        val nextIndex get() = AlarmRules.prayers.indexOf(next.name)
    }

    companion object {
        /** Follows Home: the phone's time zone decides which day is today. */
        fun at(now: Long, saved: List<SavedPrayer>, account: String?, zone: TimeZone = TimeZone.getDefault()): WidgetState {
            val next = saved.filter { it.time > now }.minByOrNull { it.time }
                ?: return NoTimes(expired = saved.isNotEmpty())
            val key = dateKey(now, zone)
            val today = saved.filter { it.date == key }.associateBy { it.name }
            val sunrise = today["Fajr"]?.sunrise
            val changes = saved.map { it.time } + listOfNotNull(sunrise) + midnightAfter(now, zone)
            return Times(
                next = next,
                sky = sky(now, today["Fajr"]?.time, sunrise, today["Asr"]?.time, today["Isha"]?.time),
                today = AlarmRules.prayers.map { name ->
                    val prayer = today[name]
                    WidgetPrayer(name, prayer?.time, if (account == null || prayer == null) null else mark(prayer, account, now))
                },
                changesAt = changes.filter { it > now }.min(),
            )
        }

        /** The same boundaries as artworkForTime in lib/data/home_artwork.dart. */
        private fun sky(now: Long, fajr: Long?, sunrise: Long?, asr: Long?, isha: Long?): Sky = when {
            fajr != null && now < fajr || isha != null && now >= isha -> Sky.NIGHT
            sunrise != null && now < sunrise -> Sky.DAWN
            asr != null && now >= asr -> Sky.EVENING
            else -> Sky.DAY
        }

        /** Another account's outcome stays hidden, as on Home. */
        private fun mark(prayer: SavedPrayer, account: String, now: Long): Mark {
            val owned = prayer.owner == account
            return when {
                // A changed calculation can move an answered prayer later. Home hides its outcome too.
                prayer.time > now -> Mark.UPCOMING
                owned && prayer.status == "confirmed" -> Mark.PRAYED
                // The alarm was off, so nobody knows whether it was prayed.
                owned && prayer.status == "missed" && prayer.bucket != "alarm_off" -> Mark.MISSED
                else -> Mark.UNANSWERED
            }
        }

        private fun dateKey(now: Long, zone: TimeZone) =
            SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = zone }.format(Date(now))

        private fun midnightAfter(now: Long, zone: TimeZone) = Calendar.getInstance(zone, Locale.US).apply {
            timeInMillis = now
            add(Calendar.DAY_OF_MONTH, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    }
}
