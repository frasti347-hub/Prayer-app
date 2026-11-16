package com.example.prayer_app.social

import android.graphics.Rect

data class AppWindow(val id: Int, val packageName: String?, val focused: Boolean, val bounds: Rect? = null)

/** Events can arrive late from Recents; only the focused application window wins. */
object FocusedAppWindow {
    fun packageName(windows: List<AppWindow>): String? =
        windows.firstOrNull { it.focused }?.packageName

    /**
     * In split screen a selected app can sit in the pane without focus. Panes
     * never overlap, while a closing or stale full-screen window overlaps the
     * focused one, so only a non-overlapping window counts.
     */
    fun otherPane(windows: List<AppWindow>, selected: Set<String>): String? {
        val focused = windows.firstOrNull { it.focused }?.bounds ?: return null
        return windows.firstOrNull { window ->
            !window.focused && window.packageName in selected &&
                window.bounds?.let { !it.isEmpty && !Rect.intersects(it, focused) } == true
        }?.packageName
    }
}
