package com.example.prayer_app.alarm

import java.util.Calendar
import java.util.TimeZone

/** Each reminder is a newly chosen instant, never a saved/default duration. */
object ReminderChoices {
    const val MAX_DELAY = 120 * 60_000L

    fun valid(now: Long, chosen: Long) = chosen > now && chosen - now <= MAX_DELAY

    fun at(now: Long, hour: Int, minute: Int, zone: TimeZone = TimeZone.getDefault()): Long? {
        if (hour !in 0..23 || minute !in 0..59) return null
        val clock = Calendar.getInstance(zone)
        val first = now - Math.floorMod(now, 60_000L) + 60_000L
        // Walking real instants handles midnight and both skipped/repeated DST hours.
        for (candidate in first..(now + MAX_DELAY) step 60_000L) {
            clock.timeInMillis = candidate
            if (clock.get(Calendar.HOUR_OF_DAY) == hour && clock.get(Calendar.MINUTE) == minute) return candidate
        }
        return null
    }
}
