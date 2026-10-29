package com.example.prayer_app.social

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.database.sqlite.SQLiteDatabase
import java.io.File

object SocialBlockerChecks {
    fun run(base: Context): Int {
        val file = File(base.cacheDir, "social-blocker-checks.db")
        val context = object : ContextWrapper(base) {
            override fun getDatabasePath(name: String) = file
            override fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
                base.getSharedPreferences("social-checks-$name", mode)
        }
        file.delete()
        val isha = 1793224800000L // 2026-10-28 22:00 UTC = Oct 29 03:00 Karachi.
        val fajr = isha + 3_600_000L
        fun db() = SQLiteDatabase.openOrCreateDatabase(file, null)
        try {
            check(!PrayerLockRepository.read(context, isha).blocked) { "Missing database must fail open" }
            db().use {
                it.execSQL("CREATE TABLE prayer_calculation_settings(time_zone TEXT)")
                it.execSQL("INSERT INTO prayer_calculation_settings VALUES('Asia/Karachi')")
                it.execSQL("CREATE TABLE prayer_schedule(date TEXT, prayer_name TEXT, effective_time INTEGER)")
                it.execSQL("CREATE TABLE prayer_instances(date TEXT, prayer_name TEXT, status TEXT)")
                it.execSQL("INSERT INTO prayer_schedule VALUES('2026-10-28','Isha',?)", arrayOf(isha))
                it.execSQL("INSERT INTO prayer_schedule VALUES('2026-10-29','Fajr',?)", arrayOf(fajr))
                it.execSQL("INSERT INTO prayer_schedule VALUES('2026-10-29','Dhuhr',?)", arrayOf(fajr + 20_000_000))
                it.execSQL("INSERT INTO prayer_instances VALUES('2026-10-28','Isha','pending')")
                it.execSQL("INSERT INTO prayer_instances VALUES('2026-10-29','Fajr','pending')")
            }
            val overnight = PrayerLockRepository.read(context, isha + 1000)
            check(overnight.blocked && overnight.prayer == "Isha" && overnight.boundary == fajr) {
                "Previous location-date Isha must cover overnight: $overnight"
            }
            db().use { it.execSQL("UPDATE prayer_instances SET status='confirmed' WHERE prayer_name='Isha'") }
            check(!PrayerLockRepository.read(context, isha + 1000).blocked) { "Committed confirmation must unlock" }
            check(PrayerLockRepository.read(context, fajr).prayer == "Fajr" && PrayerLockRepository.read(context, fajr).blocked) {
                "Boundary must use the new prayer's status"
            }
            db().use { it.execSQL("UPDATE prayer_instances SET status='missed' WHERE prayer_name='Fajr'") }
            check(PrayerLockRepository.read(context, fajr).blocked) { "Missed must keep blocking" }
            db().use { it.execSQL("DELETE FROM prayer_schedule WHERE prayer_name='Dhuhr'") }
            check(!PrayerLockRepository.read(context, fajr).blocked) { "Last stale row must fail open without a next boundary" }
            db().use { it.execSQL("UPDATE prayer_calculation_settings SET time_zone='Invalid/Zone'") }
            check(!PrayerLockRepository.read(context, isha).blocked) { "Invalid timezone must fail open" }
            context.getSharedPreferences("prayer_social_blocker", Context.MODE_PRIVATE).edit().clear().commit()
            SocialBlockerConfig.setApp(context, "com.instagram.android", true)
            SocialBlockerConfig.setEnabled(context, true)
            val pending = PrayerLockState("Fajr", true)
            check(SocialBlockerConfig.read(context).blocks("com.instagram.android", pending))
            check(SocialBlockerConfig.read(context).blocks("com.twitter.android", pending))
            SocialBlockerConfig.setApp(context, "com.twitter.android", false)
            check(!SocialBlockerConfig.read(context).blocks("com.twitter.android", pending))
            SocialBlockerConfig.setEnabled(context, false)
            check(!SocialBlockerConfig.read(context).blocks("com.instagram.android", pending))
            check("com.instagram.android" in SocialBlockerConfig.read(context).selected)
            check(runCatching { SocialBlockerConfig.setApp(context, "unrelated.app", true) }.isFailure)
            return 12
        } finally {
            file.delete()
            context.getSharedPreferences("prayer_social_blocker", Context.MODE_PRIVATE).edit().clear().commit()
        }
    }
}

