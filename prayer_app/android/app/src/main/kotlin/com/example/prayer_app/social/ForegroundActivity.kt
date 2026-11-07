package com.example.prayer_app.social

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager

/** Resolve window events without reading another app's screen content. */
object ForegroundActivity {
    fun isTransient(context: Context, packageName: String, className: String): Boolean {
        return try {
            // Some launchers use translucent themes for wallpaper. Home is always an exit.
            val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
                .resolveActivity(context.packageManager)
            if (home?.packageName == packageName) return false
            val info = context.packageManager.getActivityInfo(ComponentName(packageName, className), 0)
            val resources = context.packageManager.getResourcesForApplication(info.applicationInfo)
            val theme = resources.newTheme().apply { applyStyle(info.themeResource, true) }
            val attributes = theme.obtainStyledAttributes(intArrayOf(
                android.R.attr.windowIsTranslucent, android.R.attr.windowIsFloating))
            try { attributes.getBoolean(0, false) || attributes.getBoolean(1, false) }
            finally { attributes.recycle() }
        } catch (_: Exception) { false }
    }

    fun isActivity(context: Context, packageName: String, className: String?, changes: Int): Boolean {
        // Registered framework Activities are valid too; views/dialogs are rejected
        // by component lookup rather than by a class-name prefix.
        if (className == null || changes != 0) return false
        return try {
            context.packageManager.getActivityInfo(ComponentName(packageName, className), 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }
}
