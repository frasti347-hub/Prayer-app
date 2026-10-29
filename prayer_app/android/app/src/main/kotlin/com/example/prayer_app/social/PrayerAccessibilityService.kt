package com.example.prayer_app.social

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.PowerManager
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.ScrollView

class PrayerAccessibilityService : AccessibilityService() {
    companion object { @Volatile var connected = false; private set }
    private var foreground: String? = null
    private var overlay: View? = null
    private var message: TextView? = null
    private val manager get() = getSystemService(WindowManager::class.java)

    override fun onServiceConnected() {
        connected = true
        SocialBlockerRuntime.observe(this, this) { state ->
            val info = serviceInfo
            val events = if (state.config.active) AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED else 0
            if (info.eventTypes != events) { info.eventTypes = events; serviceInfo = info }
            val unlocked = getSystemService(PowerManager::class.java).isInteractive &&
                !getSystemService(KeyguardManager::class.java).isKeyguardLocked
            if (unlocked && state.blocks(foreground)) show(state.prayer.prayer!!) else hide()
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val packageName = event.packageName?.toString() ?: return
        // Adding our own accessibility overlay emits a window event. Do not mistake it for the app Activity.
        if (overlay != null && packageName == this.packageName &&
            event.className?.toString()?.startsWith("android.widget.") == true) return
        foreground = packageName
        // Clear immediately on leaving a target, before any database work.
        if (packageName !in SocialBlockerConfig.read(this).selected) hide()
        SocialBlockerRuntime.reconcile(this)
    }

    private fun show(prayer: String) {
        if (overlay != null) { message?.text = "$prayer is waiting"; return }
        val density = resources.displayMetrics.density
        val padding = (32 * density).toInt()
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(padding, padding, padding, padding)
            setBackgroundColor(Color.rgb(16, 24, 36))
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
        }
        message = TextView(this).apply {
            text = "$prayer is waiting"; textSize = 28f; gravity = Gravity.CENTER
            setTextColor(Color.rgb(230, 191, 121))
        }.also(content::addView)
        content.addView(TextView(this).apply {
            text = "Take a moment for your prayer. Selected apps unlock when this prayer is marked Prayed in PrayerApp."
            textSize = 18f; gravity = Gravity.CENTER; setTextColor(Color.LTGRAY)
            setPadding(0, padding, 0, padding)
        })
        content.addView(Button(this).apply {
            text = "Go to PrayerApp"
            setOnClickListener {
                foreground = null; hide()
                packageManager.getLaunchIntentForPackage(packageName)?.let {
                    it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    runCatching { startActivity(it) }
                }
            }
        })
        content.addView(Button(this).apply {
            text = "Go Home"
            setOnClickListener { foreground = null; hide(); performGlobalAction(GLOBAL_ACTION_HOME) }
        })
        val params = WindowManager.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.OPAQUE).apply {
            gravity = Gravity.CENTER
            title = "Prayer focus"
        }
        val scroll = ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(Color.rgb(16, 24, 36))
            addView(content)
        }
        try { manager.addView(scroll, params); overlay = scroll }
        catch (_: Exception) { overlay = null; message = null }
    }

    private fun hide() {
        overlay?.let { runCatching { manager.removeViewImmediate(it) } }
        overlay = null; message = null
    }

    override fun onInterrupt() { foreground = null; hide() }
    override fun onUnbind(intent: Intent?): Boolean { teardown(); return super.onUnbind(intent) }
    override fun onDestroy() { teardown(); super.onDestroy() }
    private fun teardown() {
        connected = false; foreground = null; hide()
        SocialBlockerRuntime.remove(this)
        SocialBlockerRuntime.reconcile(this)
    }
}
