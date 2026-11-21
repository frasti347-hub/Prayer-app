package app.praymate.social

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.database.sqlite.SQLiteDatabase
import app.praymate.alarm.AlarmAccount
import java.io.File

object SocialBlockerChecks {
    fun run(base: Context): Int {
        val file = File(base.cacheDir, "social-blocker-checks.db")
        val context = object : ContextWrapper(base) {
            override fun getDatabasePath(name: String) = file
            override fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
                base.getSharedPreferences("social-checks-$name", mode)
            // Keep the signed-in flag, which lives in device-protected storage, inside these checks.
            override fun createDeviceProtectedStorageContext(): Context = this
        }
        file.delete()
        val isha = 1793224800000L // 2026-10-28 22:00 UTC = Oct 29 03:00 Karachi.
        val fajr = isha + 3_600_000L
        val sunrise = fajr + 3_600_000L
        fun db() = SQLiteDatabase.openOrCreateDatabase(file, null)
        try {
            check(ForegroundActivity.isActivity(base, "${base.packageName}.test", "android.app.Activity", 0)) {
                "A registered framework Activity must work for future apps too"
            }
            val futurePackage = "org.example.future.social"
            val futureConfig = SocialConfig(true, setOf(futurePackage))
            val futureState = SocialState(futureConfig, PrayerLockState("Asr", true), true)
            check(futureState.blocks(futurePackage)) { "Blocking must support any configured package" }
            check(!futureState.blocks("org.example.unselected.social")) { "Unselected future apps must stay open" }
            check(!futureState.copy(prayer = PrayerLockState("Asr", false)).blocks(futurePackage)) {
                "Prayer confirmation must unlock future apps too"
            }
            check(FocusedAppWindow.packageName(listOf(
                AppWindow(1, "org.example.launcher", false), AppWindow(2, futurePackage, true))) == futurePackage) {
                "Recents focus selection must not depend on known social app names"
            }
            check(FocusedAppWindow.packageName(listOf(
                AppWindow(7, "com.google.android.apps.nexuslauncher", false),
                AppWindow(9, "com.instagram.android", true))) == "com.instagram.android") {
                "A late Recents event must not replace the actually focused social app"
            }
            check(FocusedAppWindow.packageName(listOf(
                AppWindow(9, "com.instagram.android", false),
                AppWindow(7, "com.google.android.apps.nexuslauncher", true))) == "com.google.android.apps.nexuslauncher") {
                "Home must clear blocking when its window really has focus"
            }
            check(FocusedAppWindow.packageName(listOf(AppWindow(9, "com.instagram.android", false))) == null) {
                "Background windows must not be mistaken for a foreground app"
            }
            val top = android.graphics.Rect(0, 0, 1080, 1180)
            val bottom = android.graphics.Rect(0, 1220, 1080, 2400)
            val full = android.graphics.Rect(0, 0, 1080, 2400)
            check(FocusedAppWindow.otherPane(listOf(AppWindow(9, "com.instagram.android", false, top),
                AppWindow(7, "org.example.notes", true, bottom)), setOf("com.instagram.android")) == "com.instagram.android") {
                "A selected app in the other split-screen pane must block"
            }
            check(FocusedAppWindow.otherPane(listOf(AppWindow(9, "com.instagram.android", false, full),
                AppWindow(7, "org.example.launcher", true, full)), setOf("com.instagram.android")) == null) {
                "A closing full-screen app behind the focused one must not block"
            }
            check(FocusedAppWindow.otherPane(listOf(AppWindow(9, "org.example.notes", false, top),
                AppWindow(7, "org.example.mail", true, bottom)), setOf("com.instagram.android")) == null)
            check(SocialBlockerConfig.nameFor(base, "com.instagram.lite") == "Instagram")
            check(SocialBlockerConfig.nameFor(base, "com.ss.android.ugc.trill") == "TikTok")
            check(!ForegroundActivity.isTransient(base, base.packageName,
                "app.praymate.MainActivity")) { "Praymate must not be mistaken for a temporary dialog" }
            val chooser = "com.google.android.gms.identitycredentials.ui.CredentialChooserActivity"
            if (runCatching { base.packageManager.getActivityInfo(
                    android.content.ComponentName("com.google.android.gms", chooser), 0) }.isSuccess) {
                check(ForegroundActivity.isTransient(base, "com.google.android.gms", chooser)) {
                    "Reddit's delegated credential chooser must retain the blocked underlying app"
                }
            }
            val home = android.content.Intent(android.content.Intent.ACTION_MAIN)
                .addCategory(android.content.Intent.CATEGORY_HOME)
                .resolveActivity(base.packageManager)
            check(home != null && ForegroundActivity.isActivity(base, home.packageName, home.className, 0)) {
                "Home must be resolvable so the overlay clears when leaving a blocked app"
            }
            check(!ForegroundActivity.isTransient(base, home.packageName, home.className)) {
                "Home must always exit blocking, even when the launcher uses a translucent theme"
            }
            val service = PrayerAccessibilityService()
            val foreground = PrayerAccessibilityService::class.java.getDeclaredField("foreground").apply { isAccessible = true }
            foreground.set(service, "com.instagram.android")
            service.onInterrupt()
            check(foreground.get(service) == "com.instagram.android") {
                "Interrupting accessibility feedback must not forget the blocked foreground app"
            }
            check(ForegroundActivity.isActivity(base, base.packageName,
                "app.praymate.MainActivity", 0)) { "Praymate must remain reachable to confirm prayer" }
            for (className in listOf("android.widget.LinearLayout", "android.view.ViewGroup",
                "android.app.Dialog", "missing.custom.Popup")) {
                check(!ForegroundActivity.isActivity(base, base.packageName, className, 0)) {
                    "An overlay or dialog must not be treated as leaving a social app: $className"
                }
            }
            check(!ForegroundActivity.isActivity(base, base.packageName,
                "app.praymate.MainActivity", 32)) { "Pane events are not app switches" }
            for (pkg in listOf("com.instagram.android", "com.reddit.frontpage")) {
                base.packageManager.getLaunchIntentForPackage(pkg)?.component?.let {
                    check(ForegroundActivity.isActivity(base, pkg, it.className, 0)) {
                        "Installed target must be detectable: $pkg"
                    }
                }
            }
            AlarmAccount.sync(context, "social-check-user")
            check(PrayerLockRepository.read(context, isha).let { !it.blocked && it.problem != null }) {
                "Missing database must fail open"
            }
            db().use {
                it.execSQL("CREATE TABLE prayer_calculation_settings(time_zone TEXT)")
                it.execSQL("INSERT INTO prayer_calculation_settings VALUES('Asia/Karachi')")
                it.execSQL("CREATE TABLE prayer_schedule(date TEXT, prayer_name TEXT, effective_time INTEGER, calculated_time INTEGER, sunrise_time INTEGER)")
                it.execSQL("CREATE TABLE prayer_instances(date TEXT, prayer_name TEXT, status TEXT)")
                it.execSQL("INSERT INTO prayer_schedule VALUES('2026-10-28','Isha',?,?,NULL)", arrayOf(isha, isha))
                it.execSQL("INSERT INTO prayer_schedule VALUES('2026-10-29','Fajr',?,?,?)", arrayOf(fajr, fajr, sunrise))
                it.execSQL("INSERT INTO prayer_schedule VALUES('2026-10-29','Dhuhr',?,?,NULL)", arrayOf(fajr + 20_000_000, fajr + 20_000_000))
                it.execSQL("INSERT INTO prayer_instances VALUES('2026-10-28','Isha','pending')")
                it.execSQL("INSERT INTO prayer_instances VALUES('2026-10-29','Fajr','pending')")
            }
            val overnight = PrayerLockRepository.read(context, isha + 1000)
            check(overnight.blocked && overnight.prayer == "Isha" && overnight.boundary == fajr) {
                "Previous location-date Isha must cover overnight: $overnight"
            }
            AlarmAccount.sync(context, null)
            check(PrayerLockRepository.read(context, isha + 1000).let {
                !it.blocked && it.boundary == null && it.problem == null
            }) { "Signed out, nothing can be answered, so no app may be blocked" }
            AlarmAccount.sync(context, "social-check-user")
            check(PrayerLockRepository.read(context, isha + 1000).blocked) { "Signing back in must resume blocking" }
            check(PrayerLockRepository.read(context, fajr - 1).let {
                it.blocked && it.prayer == "Isha" && it.boundary == fajr
            }) { "Isha must remain active until the instant Fajr begins" }
            db().use { it.execSQL("UPDATE prayer_instances SET status='confirmed' WHERE prayer_name='Isha'") }
            check(!PrayerLockRepository.read(context, isha + 1000).blocked) { "Committed confirmation must unlock" }
            check(PrayerLockRepository.read(context, fajr).prayer == "Fajr" && PrayerLockRepository.read(context, fajr).blocked) {
                "Boundary must use the new prayer's status"
            }
            db().use { it.execSQL("UPDATE prayer_instances SET status='missed' WHERE prayer_name='Fajr'") }
            check(PrayerLockRepository.read(context, fajr).blocked) { "Missed must keep blocking" }
            check(PrayerLockRepository.read(context, sunrise - 1).let { it.blocked && it.boundary == sunrise }) {
                "Unconfirmed Fajr must block only until sunrise, with a sunrise wakeup"
            }
            check(PrayerLockRepository.read(context, sunrise).let {
                !it.blocked && it.prayer == null && it.boundary == fajr + 20_000_000 && it.problem == null
            }) { "Sunrise must end Fajr blocking and schedule the next prayer" }
            check(!PrayerLockRepository.read(context, fajr + 19_999_999).blocked) { "Sunrise-to-Dhuhr gap must stay open" }
            db().use {
                it.execSQL("UPDATE prayer_schedule SET effective_time=calculated_time+7200000")
            }
            check(PrayerLockRepository.read(context, fajr).let { it.prayer == "Fajr" && it.blocked }) {
                "A delayed alarm must not delay the prayer's start"
            }
            check(!PrayerLockRepository.read(context, sunrise).blocked) { "Alarm overrides must not extend Fajr" }
            db().use { it.execSQL("UPDATE prayer_instances SET status='confirmed' WHERE prayer_name='Fajr'") }
            check(!PrayerLockRepository.read(context, fajr).blocked) { "Confirmed Fajr must unlock during its window" }
            db().use { it.execSQL("UPDATE prayer_schedule SET sunrise_time=NULL WHERE prayer_name='Fajr'") }
            check(!PrayerLockRepository.read(context, fajr).blocked) { "Missing sunrise must fail open rather than extend Fajr" }
            db().use {
                it.execSQL("UPDATE prayer_schedule SET sunrise_time=? WHERE prayer_name='Fajr'", arrayOf(sunrise))
                for ((offset, name) in listOf("Asr", "Maghrib", "Isha", "Fajr").withIndex()) {
                    val at = fajr + 24_000_000L + offset * 3_600_000L
                    val date = if (offset == 3) "2026-10-30" else "2026-10-29"
                    it.execSQL("INSERT INTO prayer_schedule VALUES(?,?,?,?,NULL)", arrayOf<Any>(date, name, at + 7_200_000, at))
                    it.execSQL("INSERT INTO prayer_instances VALUES(?,?,'pending')", arrayOf(date, name))
                }
                it.execSQL("INSERT INTO prayer_instances VALUES('2026-10-29','Dhuhr','pending')")
            }
            for ((offset, name) in listOf("Dhuhr", "Asr", "Maghrib", "Isha").withIndex()) {
                val at = if (offset == 0) fajr + 20_000_000L else fajr + 24_000_000L + (offset - 1) * 3_600_000L
                val end = fajr + 24_000_000L + offset * 3_600_000L
                check(PrayerLockRepository.read(context, at).let { it.prayer == name && it.blocked && it.boundary == end }) {
                    "$name must block from its calculated start until the next prayer"
                }
                db().use { it.execSQL("UPDATE prayer_instances SET status='confirmed' WHERE prayer_name=?", arrayOf(name)) }
                check(!PrayerLockRepository.read(context, end - 1).blocked) { "Confirmed $name must unlock until its window ends" }
            }
            db().use { it.execSQL("DELETE FROM prayer_schedule WHERE prayer_name='Dhuhr'") }
            check(!PrayerLockRepository.read(context, fajr).blocked) { "Last stale row must fail open without a next boundary" }
            db().use { it.execSQL("UPDATE prayer_calculation_settings SET time_zone='Invalid/Zone'") }
            check(!PrayerLockRepository.read(context, isha).blocked) { "Invalid timezone must fail open" }
            context.getSharedPreferences("prayer_social_blocker", Context.MODE_PRIVATE).edit().clear().commit()
            SocialBlockerConfig.setApp(context, "com.instagram.android", true)
            SocialBlockerConfig.setEnabled(context, true)
            val pending = PrayerLockState("Fajr", true)
            check(SocialBlockerConfig.read(context).blocks("com.instagram.android", pending))
            check(SocialBlockerConfig.read(context).blocks("com.instagram.lite", pending)) {
                "Instagram Lite must block with Instagram"
            }
            check(SocialBlockerConfig.read(context).blocks("com.twitter.android", pending))
            SocialBlockerConfig.setApp(context, "com.twitter.android", false)
            check(!SocialBlockerConfig.read(context).blocks("com.twitter.android", pending))
            SocialBlockerConfig.setEnabled(context, false)
            check(!SocialBlockerConfig.read(context).blocks("com.instagram.android", pending))
            check("com.instagram.android" in SocialBlockerConfig.read(context).selected)
            SocialBlockerConfig.setEnabled(context, true)
            check("com.twitter.android" !in SocialBlockerConfig.read(context).selected) {
                "Re-enabling must preserve deselected apps"
            }
            for (pkg in SocialBlockerConfig.apps.keys) SocialBlockerConfig.setApp(context, pkg, false)
            SocialBlockerConfig.setEnabled(context, false)
            SocialBlockerConfig.setEnabled(context, true)
            check(SocialBlockerConfig.read(context).selected.isEmpty()) { "An empty selection must stay empty" }
            check(runCatching { SocialBlockerConfig.setApp(context, "unrelated.app", true) }.isFailure)
            for (pkg in listOf("com.facebook.katana", "com.zhiliaoapp.musically")) {
                SocialBlockerConfig.setApp(context, pkg, true)
                check(SocialBlockerConfig.read(context).blocks(pkg, pending)) { "$pkg must block when selected" }
                check(!SocialBlockerConfig.read(context).blocks(pkg, PrayerLockState("Fajr", false))) {
                    "$pkg must unlock after prayer confirmation"
                }
                SocialBlockerConfig.setApp(context, pkg, false)
                check(!SocialBlockerConfig.read(context).blocks(pkg, pending)) { "$pkg must respect deselection" }
            }
            return 41
        } finally {
            file.delete()
            for (name in listOf("prayer_social_blocker", "prayer_alarm_account", "prayer_alarm_session"))
                context.getSharedPreferences(name, Context.MODE_PRIVATE).edit().clear().commit()
        }
    }
}

