package app.praymate.widget

import android.content.Context
import android.content.ContextWrapper
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import java.io.File
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

/** Fixed prayers in a fixed zone, never the account database. */
object WidgetChecks {
    private const val ME = "widget-user"
    private val zone = TimeZone.getTimeZone("Asia/Karachi")
    private val times = listOf("Fajr" to "5:12", "Dhuhr" to "12:48", "Asr" to "16:20", "Maghrib" to "18:03", "Isha" to "19:24")

    private fun at(day: Int, clock: String): Long = Calendar.getInstance(zone, Locale.US).apply {
        clear()
        val (hour, minute) = clock.split(':').map(String::toInt)
        set(2026, Calendar.OCTOBER, day, hour, minute)
    }.timeInMillis

    private fun day(day: Int) = times.map { (name, clock) ->
        SavedPrayer("2026-10-$day", name, at(day, clock), if (name == "Fajr") at(day, "6:30") else null)
    }
    private val saved = day(18) + day(19) + day(20)

    private fun with(vararg outcomes: Pair<String, SavedPrayer.() -> SavedPrayer>) = saved.map { prayer ->
        outcomes.firstOrNull { it.first == prayer.name && prayer.date == "2026-10-19" }?.second?.invoke(prayer) ?: prayer
    }

    private fun state(clock: String, prayers: List<SavedPrayer> = saved, account: String? = ME) =
        WidgetState.at(at(19, clock), prayers, account, zone) as WidgetState.Times

    private fun same(actual: Any?, expected: Any?, message: String) =
        check(actual == expected) { "$message: expected $expected but was $actual" }

    fun run(base: Context, pictures: File): Int {
        var count = 0

        // The sky follows the clock while the text shows the next prayer.
        for ((clock, sky, next) in listOf(
            Triple("0:05", Sky.NIGHT, "Fajr"), Triple("5:11", Sky.NIGHT, "Fajr"), Triple("5:12", Sky.DAWN, "Dhuhr"),
            Triple("6:30", Sky.DAY, "Dhuhr"), Triple("12:48", Sky.DAY, "Asr"), Triple("16:20", Sky.EVENING, "Maghrib"),
            Triple("18:03", Sky.EVENING, "Isha"), Triple("19:24", Sky.NIGHT, "Fajr"))) {
            same(state(clock).sky, sky, "Sky at $clock"); same(state(clock).next.name, next, "Next prayer at $clock")
        }
        same(state("19:24").next.date, "2026-10-20", "Fajr after Isha is tomorrow's")
        count++

        // Each drawing waits for the next prayer, sunrise or midnight.
        for ((clock, change) in listOf("5:12" to at(19, "6:30"), "6:30" to at(19, "12:48"), "19:24" to at(20, "0:00"), "0:00" to at(19, "5:12")))
            same(state(clock).changesAt, change, "Next change after $clock")
        // Cuba's clocks go back from 1:00 to 0:00, so 1 November 2026 starts at 4:00 UTC.
        val havana = TimeZone.getTimeZone("America/Havana")
        val start = 1_793_505_600_000L
        same((WidgetState.at(start - 60_000, listOf(SavedPrayer("2026-11-01", "Fajr", start + 6 * 3_600_000L)), ME, havana)
            as WidgetState.Times).changesAt, start, "Midnight when summer time ends")
        count++

        // Without today's times the sky uses the same fixed hours as Home.
        for ((clock, sky) in listOf("2:00" to Sky.NIGHT, "6:00" to Sky.DAY, "16:00" to Sky.EVENING, "20:00" to Sky.NIGHT))
            same(state(clock, day(20)).sky, sky, "Sky without today's times at $clock")
        count++

        val outcomes = with(
            "Fajr" to { copy(status = "confirmed", bucket = "bright_green", owner = ME) },
            "Dhuhr" to { copy(status = "missed", bucket = "red", owner = ME) },
            "Asr" to { copy(status = "missed", bucket = "alarm_off", owner = ME) },
            // Answered, then moved later by another calculation method.
            "Isha" to { copy(status = "confirmed", bucket = "bright_green", owner = ME) })
        same(state("18:10", outcomes).today.map { it.mark },
            listOf(Mark.PRAYED, Mark.MISSED, Mark.UNANSWERED, Mark.UNANSWERED, Mark.UPCOMING), "Marks")
        same(state("18:10", outcomes, "someone-else").today.map { it.mark },
            listOf(Mark.UNANSWERED, Mark.UNANSWERED, Mark.UNANSWERED, Mark.UNANSWERED, Mark.UPCOMING), "Another account's marks")
        same(state("18:10", outcomes, null).today.map { it.mark }, List(5) { null }, "Signed-out marks")
        count++

        same(WidgetState.at(at(19, "12:00"), emptyList(), ME, zone), WidgetState.NoTimes(expired = false), "No saved times")
        same(WidgetState.at(at(25, "12:00"), saved, ME, zone), WidgetState.NoTimes(expired = true), "Expired times")
        count++

        readsSavedRows(base); count++
        drawPictures(base, pictures, outcomes); count++
        return count
    }

    private fun readsSavedRows(base: Context) {
        val file = File(base.cacheDir, "widget-instrumentation.db")
        val context = object : ContextWrapper(base) { override fun getDatabasePath(name: String) = file }
        file.delete()
        try {
            check(PrayerWidgets.saved(context, at(19, "12:00")).isEmpty()) { "A missing database returned prayers" }
            check(!file.exists()) { "Reading created a database, which Dart would then not set up" }
            SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
                db.execSQL("CREATE TABLE prayer_schedule (date TEXT, prayer_name TEXT, effective_time INTEGER, sunrise_time INTEGER)")
                db.execSQL("CREATE TABLE prayer_instances (date TEXT, prayer_name TEXT, status TEXT, response_bucket TEXT, history_user_id TEXT)")
                saved.forEach { db.execSQL("INSERT INTO prayer_schedule VALUES(?,?,?,?)", arrayOf<Any?>(it.date, it.name, it.time, it.sunrise)) }
                db.execSQL("INSERT INTO prayer_instances VALUES('2026-10-19','Fajr','confirmed','bright_green','$ME')")
            }
            val expected = with("Fajr" to { copy(status = "confirmed", bucket = "bright_green", owner = ME) })
            check(PrayerWidgets.saved(context, at(19, "12:00")).toSet() == expected.toSet()) { "Saved rows were read wrongly" }
            val late = at(19, "12:00") + 30 * 86_400_000L
            same(WidgetState.at(late, PrayerWidgets.saved(context, late), ME, zone), WidgetState.NoTimes(expired = true), "Times that ran out weeks ago")
        } finally { file.delete() }
    }

    /** Kept for a person to look at. The checks only prove that drawing works at every size. */
    private fun drawPictures(base: Context, folder: File, outcomes: List<SavedPrayer>) {
        folder.deleteRecursively(); folder.mkdirs()
        val art = PrayerWidgetArt(base)
        val phone = TimeZone.getDefault()
        TimeZone.setDefault(zone)
        try {
            fun save(name: String, state: WidgetState, size: WidgetSize, width: Float = size.width, height: Float = size.height) {
                val picture = art.draw(state, size, (width * 3).toInt(), (height * 3).toInt(), 84f)
                check(picture.getPixel(0, 0) == 0) { "$name has square corners" }
                check(picture.getPixel(picture.width / 2, picture.height / 2) ushr 24 == 255) { "$name is not filled" }
                File(folder, "$name.png").outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
            for (size in WidgetSize.entries) {
                val prefix = size.name.lowercase(Locale.US)
                for ((name, clock) in listOf("dawn" to "5:40", "day" to "13:30", "evening" to "17:15", "isha" to "18:30", "night" to "22:40"))
                    save("$prefix-$name", state(clock, outcomes), size)
                // The picker's preview images are these two drawings.
                save("$prefix-preview", state("13:30", saved.map { it.copy(status = "confirmed", owner = ME) }.map {
                    if (it.time > at(19, "13:30")) it.copy(status = "pending", owner = null) else it
                }), size)
                save("$prefix-signed-out", state("13:30", outcomes, null), size)
                save("$prefix-empty", WidgetState.NoTimes(expired = false), size)
                save("$prefix-expired", WidgetState.NoTimes(expired = true), size)
                save("$prefix-short", state("17:15", outcomes), size, size.width, 115f)
                save("$prefix-tall", state("17:15", outcomes), size, size.width, 300f)
                save("$prefix-broad", state("17:15", outcomes), size, size.width * 1.7f, 190f)
            }
            // The roof covers the middle of the time, so every digit is drawn there.
            for (digit in 0..9) {
                val now = at(19, "13:30")
                val clock = "${if (digit == 0) 10 else digit}:${digit % 6}$digit"
                save("digit-$digit", WidgetState.at(now, day(19).map {
                    if (it.name == "Asr") it.copy(time = at(20, clock)) else it.copy(time = now - 1)
                }, ME, zone), WidgetSize.WIDE)
            }
        } finally { TimeZone.setDefault(phone) }
    }
}
