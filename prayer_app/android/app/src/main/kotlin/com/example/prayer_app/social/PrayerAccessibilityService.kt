package com.example.prayer_app.social

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.Intent
import android.graphics.PixelFormat
import android.os.Build
import android.os.PowerManager
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.Button
import com.example.prayer_app.R

class PrayerAccessibilityService : AccessibilityService() {
    companion object { @Volatile var connected = false; private set }
    private var foreground: String? = null
    private var overlay: View? = null
    private val manager get() = getSystemService(WindowManager::class.java)

    override fun onServiceConnected() {
        connected = true
        SocialBlockerRuntime.observe(this, this) { state ->
            val info = serviceInfo
            val events = if (state.config.active) AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED else 0
            if (info.eventTypes != events) { info.eventTypes = events; serviceInfo = info }
            render(state)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val packageName = event.packageName?.toString() ?: return
        val activity = ForegroundActivity.isActivity(this, packageName, event.className?.toString(),
            event.contentChangeTypes)
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0) {
            android.util.Log.d("PrayerFocus", "Window $packageName/${event.className} activity=$activity")
        }
        // Panes, dialogs, IMEs and our own overlay also send window-state events.
        // Only an Activity transition can replace the underlying foreground app.
        if (!activity) return
        if (foreground == packageName) {
            // Unlock can send the same Activity after USER_PRESENT, once keyguard
            // actually clears. Reapply the cached decision without another DB read.
            SocialBlockerRuntime.latest?.let(::render)
            return
        }
        val selected = SocialBlockerConfig.read(this).selected
        // Credential/permission chooser Activities can belong to a different package
        // while the selected social app remains visible underneath them.
        if (packageName != this.packageName && foreground in selected && ForegroundActivity.isTransient(this, packageName,
                event.className.toString())) return
        foreground = packageName
        // Clear immediately on leaving a target, before any database work.
        if (packageName !in selected) hide()
        SocialBlockerRuntime.reconcile(this)
    }

    private fun render(state: SocialState) {
        val unlocked = getSystemService(PowerManager::class.java).isInteractive &&
            !getSystemService(KeyguardManager::class.java).isKeyguardLocked
        if (unlocked && state.blocks(foreground)) show() else hide()
    }

    private fun show() {
        if (overlay != null) return
        val content = LayoutInflater.from(this).inflate(R.layout.prayer_focus_overlay, null)
        content.findViewById<Button>(R.id.prayer_focus_back).setOnClickListener {
            foreground = null; hide(); performGlobalAction(GLOBAL_ACTION_HOME)
        }
        // Keep controls clear of gestures/cutouts while the background fills the display.
        content.setOnApplyWindowInsetsListener { view, insets ->
            if (Build.VERSION.SDK_INT >= 30) {
                val safe = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(safe.left, safe.top, safe.right, safe.bottom)
            } else {
                view.setPadding(insets.systemWindowInsetLeft, insets.systemWindowInsetTop,
                    insets.systemWindowInsetRight, insets.systemWindowInsetBottom)
            }
            insets
        }
        val params = WindowManager.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN, PixelFormat.OPAQUE).apply {
            gravity = Gravity.CENTER
            title = "Prayer focus"
            // Cover system-bar and camera-cutout areas as well as the app content.
            if (Build.VERSION.SDK_INT >= 30) {
                setFitInsetsTypes(0)
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            } else {
                flags = flags or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                if (Build.VERSION.SDK_INT >= 28) {
                    layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
            }
        }
        try { manager.addView(content, params); overlay = content; content.requestApplyInsets() }
        catch (_: Exception) { overlay = null }
    }

    private fun hide() {
        overlay?.let { runCatching { manager.removeViewImmediate(it) } }
        overlay = null
    }

    // This interrupts spoken/haptic feedback, not the user's blocking session.
    override fun onInterrupt() = Unit
    override fun onUnbind(intent: Intent?): Boolean { teardown(); return super.onUnbind(intent) }
    override fun onDestroy() { teardown(); super.onDestroy() }
    private fun teardown() {
        connected = false; foreground = null; hide()
        SocialBlockerRuntime.remove(this)
        SocialBlockerRuntime.reconcile(this)
    }
}
