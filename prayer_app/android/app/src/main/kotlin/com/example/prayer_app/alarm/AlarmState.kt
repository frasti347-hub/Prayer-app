package com.example.prayer_app.alarm

/** Pure alarm rules shared by restoration, callbacks and user responses. */
object AlarmRules {
    val prayers = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")
    fun bucket(fires: Int): String = when (fires) {
        1 -> "bright_green"
        2 -> "green_yellow"
        3 -> "yellow_green"
        4 -> "lime_yellow"
        else -> "yellow"
    }
    fun terminal(status: String) = status == "confirmed" || status == "missed"
    fun expired(now: Long, cutoff: Long?) = cutoff != null && now >= cutoff
    fun mayFire(status: String, due: Long?, expected: Long, now: Long, cutoff: Long?) =
        status == "pending" && due == expected && now >= expected && !expired(now, cutoff)
}
