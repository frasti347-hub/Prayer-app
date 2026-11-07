package com.example.prayer_app.social

data class AppWindow(val id: Int, val packageName: String?, val focused: Boolean)

/** Events can arrive late from Recents; only the focused application window wins. */
object FocusedAppWindow {
    fun packageName(windows: List<AppWindow>): String? =
        windows.firstOrNull { it.focused }?.packageName
}
