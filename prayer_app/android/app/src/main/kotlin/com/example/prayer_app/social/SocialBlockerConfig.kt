package com.example.prayer_app.social

import android.content.ComponentName
import android.content.Context
import android.provider.Settings

data class SocialConfig(val enabled: Boolean, val selected: Set<String>) {
    val active get() = enabled && selected.isNotEmpty()
    fun blocks(packageName: String?, prayer: PrayerLockState) = active && prayer.blocked && packageName in selected
}

object SocialBlockerConfig {
    val apps = linkedMapOf("com.instagram.android" to "Instagram", "com.twitter.android" to "X",
        "com.reddit.frontpage" to "Reddit", "com.facebook.katana" to "Facebook",
        "com.zhiliaoapp.musically" to "TikTok")
    private fun prefs(context: Context) = context.getSharedPreferences("prayer_social_blocker", Context.MODE_PRIVATE)
    fun read(context: Context): SocialConfig {
        val preferences = prefs(context)
        return SocialConfig(preferences.getBoolean("enabled", false), apps.keys.filter {
            preferences.getBoolean(it, false)
        }.toSet())
    }
    fun setEnabled(context: Context, enabled: Boolean) {
        val editor = prefs(context).edit().putBoolean("enabled", enabled)
        // Select defaults only on first use; an off/on cycle must retain the user's choices.
        if (enabled && !prefs(context).contains("enabled")) apps.keys.forEach { editor.putBoolean(it, true) }
        check(editor.commit())
        SocialBlockerRuntime.reconcile(context)
    }
    fun setApp(context: Context, packageName: String, enabled: Boolean) {
        require(packageName in apps) { "Unsupported app" }
        check(prefs(context).edit().putBoolean(packageName, enabled).commit())
        SocialBlockerRuntime.reconcile(context)
    }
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
