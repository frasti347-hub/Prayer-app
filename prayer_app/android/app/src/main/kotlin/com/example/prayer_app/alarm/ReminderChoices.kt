package com.example.prayer_app.alarm

/** Each reminder is a newly chosen instant, never a saved/default duration. */
object ReminderChoices {
    const val MAX_DELAY = 120 * 60_000L

    fun valid(now: Long, chosen: Long) = chosen > now && chosen - now <= MAX_DELAY

    fun afterMinutes(now: Long, minutes: Int): Long? {
        if (minutes !in 1..120) return null
        val delay = minutes * 60_000L
        if (now > Long.MAX_VALUE - delay) return null
        // Elapsed minutes from confirmation, including across midnight/DST changes.
        return now + delay
    }
}
