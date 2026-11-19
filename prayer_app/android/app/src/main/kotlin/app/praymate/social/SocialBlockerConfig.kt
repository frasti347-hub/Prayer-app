package app.praymate.social

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.SystemClock
import android.provider.AlarmClock
import android.provider.Settings
import android.provider.Telephony
import android.telecom.TelecomManager
import java.io.ByteArrayOutputStream

data class SocialConfig(val enabled: Boolean, val selected: Set<String>) {
    val active get() = enabled && selected.isNotEmpty()
    fun blocks(packageName: String?, prayer: PrayerLockState) = active && prayer.blocked && packageName in selected
}

object SocialBlockerConfig {
    val apps = linkedMapOf("com.instagram.android" to "Instagram", "com.twitter.android" to "X",
        "com.reddit.frontpage" to "Reddit", "com.facebook.katana" to "Facebook",
        "com.zhiliaoapp.musically" to "TikTok")
    /** Other builds of the same app, blocked whenever the main app is selected. */
    val variants = mapOf(
        "com.instagram.android" to listOf("com.instagram.lite"),
        "com.twitter.android" to listOf("com.twitter.android.lite"),
        "com.facebook.katana" to listOf("com.facebook.lite"),
        "com.zhiliaoapp.musically" to listOf("com.ss.android.ugc.trill", "com.zhiliaoapp.musically.go"))
    fun packagesFor(app: String) = listOf(app) + variants[app].orEmpty()
    /** The display name for a main app, one of its other builds, or an app the user added. */
    fun nameFor(context: Context, packageName: String?): String? = apps[packageName]
        ?: variants.entries.firstOrNull { packageName in it.value }?.let { apps[it.key] }
        ?: packageName?.takeIf { it in customApps(context) }?.let { customName(context, it) }
    private const val CUSTOM = "custom_apps"
    private fun prefs(context: Context) = context.getSharedPreferences("prayer_social_blocker", Context.MODE_PRIVATE)
    /** Apps the user added beyond the five above, in the order they were added. */
    fun customApps(context: Context): List<String> =
        prefs(context).getString(CUSTOM, null)?.split(',')?.filter { it.isNotEmpty() }.orEmpty()
    fun read(context: Context): SocialConfig {
        val preferences = prefs(context)
        return SocialConfig(preferences.getBoolean("enabled", false), apps.keys.filter {
            preferences.getBoolean(it, false)
        }.flatMap(::packagesFor).toSet() + customApps(context).filter { preferences.getBoolean(it, false) }
            .let { added -> if (added.isEmpty()) added else added - protectedApps(context) })
    }
    fun setEnabled(context: Context, enabled: Boolean) {
        val editor = prefs(context).edit().putBoolean("enabled", enabled)
        // Select defaults only on first use; an off/on cycle must retain the user's choices.
        if (enabled && !prefs(context).contains("enabled")) apps.keys.forEach { editor.putBoolean(it, true) }
        check(editor.commit())
        SocialBlockerRuntime.reconcile(context)
    }
    fun setApp(context: Context, packageName: String, enabled: Boolean) {
        require(packageName in apps || packageName in customApps(context)) { "Unsupported app" }
        check(prefs(context).edit().putBoolean(packageName, enabled).commit())
        SocialBlockerRuntime.reconcile(context)
    }
    /** Adds an installed app to the list, switched on. Adding it again changes nothing. */
    fun addApp(context: Context, packageName: String) {
        val list = customApps(context)
        if (packageName in list) return
        require(packageName in blockable(context)) { "Unsupported app" }
        check(prefs(context).edit().putString(CUSTOM, (list + packageName).joinToString(","))
            .putBoolean(packageName, true).putString("name:$packageName", label(context, packageName)).commit())
        SocialBlockerRuntime.reconcile(context)
    }
    fun removeApp(context: Context, packageName: String) {
        val list = customApps(context)
        if (packageName !in list) return
        check(prefs(context).edit().putString(CUSTOM, (list - packageName).joinToString(","))
            .remove(packageName).remove("name:$packageName").commit())
        SocialBlockerRuntime.reconcile(context)
    }
    @Volatile private var protectedCache: Pair<Long, Set<String>>? = null

    /**
     * Apps that are never blocked, so a block can't stop someone calling or texting
     * for help, hearing an alarm, leaving through the home screen or turning the
     * blocker off. Read again at most every 5 seconds, because the default phone,
     * SMS or home app can change after an app was added.
     */
    fun protectedApps(context: Context): Set<String> {
        val now = SystemClock.elapsedRealtime()
        protectedCache?.let { (at, apps) -> if (now - at < 5_000) return apps }
        val pm = context.packageManager
        fun handlers(intent: Intent) = runCatching {
            pm.queryIntentActivities(intent, 0).map { it.activityInfo.packageName }
        }.getOrDefault(emptyList())
        val apps = buildSet {
            add(context.packageName)
            addAll(handlers(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)))
            addAll(handlers(Intent(Settings.ACTION_SETTINGS)))
            addAll(handlers(Intent(Intent.ACTION_DIAL)))
            addAll(handlers(Intent(AlarmClock.ACTION_SHOW_ALARMS)))
            runCatching { context.getSystemService(TelecomManager::class.java)?.defaultDialerPackage }
                .getOrNull()?.let(::add)
            runCatching { Telephony.Sms.getDefaultSmsPackage(context) }.getOrNull()?.let(::add)
            addAll(listOf("com.android.settings", "com.android.phone", "com.android.dialer",
                "com.google.android.dialer", "com.android.emergency", "com.google.android.apps.safetyhub",
                "com.android.deskclock", "com.google.android.deskclock"))
        }
        protectedCache = now to apps
        return apps
    }

    /**
     * Launcher apps the user may add: everything except [protectedApps], the five
     * built in apps and their other builds, which have their own switches, and apps
     * already added.
     */
    fun blockable(context: Context): Set<String> {
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val excluded = protectedApps(context) + apps.keys.flatMap(::packagesFor) + customApps(context)
        return context.packageManager.queryIntentActivities(launcher, 0).map { it.activityInfo.packageName }
            .filter { it !in excluded }.toSet()
    }
    fun label(context: Context, packageName: String): String? = runCatching {
        val pm = context.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(packageName, 0)).toString()
    }.getOrNull()
    /** The installed app's name, or the name it had when it was added if it is gone. */
    fun customName(context: Context, packageName: String) = label(context, packageName)
        ?: prefs(context).getString("name:$packageName", null) ?: packageName
    fun installed(context: Context, packageName: String) =
        runCatching { context.packageManager.getPackageInfo(packageName, 0); true }.getOrDefault(false)
    /** The app's launcher icon as a 96 pixel PNG, or null when it isn't installed. */
    fun icon(context: Context, packageName: String): ByteArray? = runCatching {
        val drawable = context.packageManager.getApplicationIcon(packageName)
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, 96, 96)
        drawable.draw(Canvas(bitmap))
        ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            bitmap.recycle()
            out.toByteArray()
        }
    }.getOrNull()
    private fun granted(context: Context, key: String, service: Class<*>): Boolean {
        val expected = ComponentName(context, service)
        return Settings.Secure.getString(context.contentResolver, key)?.split(':')?.any {
            ComponentName.unflattenFromString(it) == expected
        } == true
    }
    fun accessibility(context: Context) = Settings.Secure.getInt(context.contentResolver,
        Settings.Secure.ACCESSIBILITY_ENABLED, 0) == 1 && granted(context,
        Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES, PrayerAccessibilityService::class.java)
    fun audioAccess(context: Context) = granted(context, "enabled_notification_listeners", PrayerMediaListener::class.java)
}
