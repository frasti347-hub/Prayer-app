package app.praymate.social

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
import android.view.accessibility.AccessibilityWindowInfo
import android.widget.Button
import app.praymate.R

class PrayerAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile var connected = false; private set
        @Volatile private var running: PrayerAccessibilityService? = null

        /** Turns the service off in Android's Accessibility settings. False when it is not running to do so. */
        fun release(): Boolean {
            val service = running ?: return false
            service.disableSelf()
            return true
        }
    }
    private var foreground: String? = null
    private var overlay: View? = null
    private val packages = mutableMapOf<Int, String>()
    private val activities = android.util.LruCache<Int, String>(64)
    private val dialogOwners = android.util.LruCache<Int, String>(64)
    private val refreshWindow = Runnable { refreshForeground() }
    private var unresolvedRetries = 0
    private val retryDelays = longArrayOf(100, 250, 500, 1000)
    private var recentSelected: Pair<String, Long>? = null
    private var activityFallback: AppWindow? = null
    private fun isHome(pkg: String) = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        .resolveActivity(packageManager)?.packageName == pkg
    private val manager get() = getSystemService(WindowManager::class.java)

    override fun onServiceConnected() {
        connected = true
        running = this
        SocialBlockerRuntime.observe(this, this) { state ->
            val events = if (state.config.active) AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED or
                AccessibilityEvent.TYPE_WINDOWS_CHANGED else 0
            // Null once disableSelf() or Settings has cut the connection.
            serviceInfo?.let { info ->
                if (info.eventTypes != events) { info.eventTypes = events; serviceInfo = info }
            }
            render(state)
            if (state.config.active) scheduleWindowRefresh()
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        if (event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            event.packageName?.toString()?.let { pkg ->
                packages[event.windowId] = pkg
                if (ForegroundActivity.isActivity(this, pkg, event.className?.toString(), event.contentChangeTypes)) {
                    activities.put(event.windowId, event.className.toString())
                    if (!isHome(pkg)) activityFallback = AppWindow(event.windowId, pkg, true)
                    if (pkg in SocialBlockerConfig.read(this).selected)
                        recentSelected = pkg to android.os.SystemClock.uptimeMillis()
                }
            }
        }
        scheduleWindowRefresh()
    }

    private fun scheduleWindowRefresh() {
        unresolvedRetries = 0
        SocialBlockerRuntime.main.removeCallbacks(refreshWindow)
        SocialBlockerRuntime.main.postDelayed(refreshWindow, 50)
    }

    private fun refreshForeground() {
        val visible = windows
        val ids = visible.map { it.id }.toSet()
        packages.keys.retainAll(ids)
        val apps = visible.filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION }.map { window ->
            // Use event metadata when available. On service reconnect/Recents resume,
            // inspect only the root's package identifier, never its text or descendants.
            val pkg = packages[window.id] ?: run {
                val root = if (Build.VERSION.SDK_INT >= 33) window.getRoot(0) else window.root
                try {
                    root?.packageName?.toString()?.also { packages[window.id] = it }
                } finally { root?.recycle() }
            }
            AppWindow(window.id, pkg, window.isFocused, android.graphics.Rect().also(window::getBoundsInScreen))
        }.toMutableList()
        // Some apps exclude their window from Accessibility metadata. Use their
        // validated Activity event only in that case. A late launcher event cannot
        // replace it: Home must actually appear as the focused application window.
        if (apps.isEmpty()) activityFallback?.let(apps::add)
        var packageName = FocusedAppWindow.packageName(apps)
        if (packageName == null) {
            // A newly restored window can exist before its root is available.
            if (apps.any { it.focused } && unresolvedRetries < retryDelays.size) {
                SocialBlockerRuntime.main.removeCallbacks(refreshWindow)
                SocialBlockerRuntime.main.postDelayed(refreshWindow, retryDelays[unresolvedRetries++])
            }
            return
        }
        val focusedId = apps.first { it.focused }.id
        if (isHome(packageName)) activityFallback = null
        val selected = SocialBlockerConfig.read(this).selected
        val activity = activities.get(focusedId)
        if (foreground in selected && packageName != foreground && packageName !in selected) {
            // Remember provenance before a delegate's Activity event arrives. Its
            // underlying app may not be exposed as an interactive window at all.
            dialogOwners.put(focusedId, foreground!!)
        }
        if (dialogOwners.get(focusedId) == null && packageName !in selected) {
            // A social Activity may hand focus to its chooser inside the 50ms
            // coalescing interval, before it ever becomes our tracked foreground.
            recentSelected?.takeIf { android.os.SystemClock.uptimeMillis() - it.second < 1500 }
                ?.first?.let { dialogOwners.put(focusedId, it) }
        }
        if (packageName != this.packageName && activity != null &&
            ForegroundActivity.isTransient(this, packageName, activity)) {
            // Recents may restore a credential chooser above a selected task.
            // Recover its underlying app even if the previous foreground was Home.
            packageName = dialogOwners.get(focusedId)?.takeIf { it in selected }
                ?: foreground?.takeIf { it in selected } ?: packageName
        }
        if (packageName !in selected) FocusedAppWindow.otherPane(apps, selected)?.let { packageName = it }
        if (foreground == packageName) {
            // Unlock can send the same Activity after USER_PRESENT, once keyguard
            // actually clears. Reapply the cached decision without another DB read.
            SocialBlockerRuntime.latest?.let(::render)
            return
        }
        foreground = packageName
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0)
            android.util.Log.d("PrayerFocus", "Focused app=$packageName window=$focusedId")
        // Clear immediately on leaving a target, before any database work.
        if (packageName !in selected) hide()
        // Cover a selected app from the cached decision at once. Boundaries and
        // schedule commits keep it current; read again only when it may be stale.
        val cached = SocialBlockerRuntime.latest
        cached?.let(::render)
        val boundaryPassed = cached?.prayer?.boundary?.let { it <= System.currentTimeMillis() } == true
        if (cached == null || cached.prayer.problem != null || boundaryPassed) SocialBlockerRuntime.reconcile(this)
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
        SocialBlockerRuntime.main.removeCallbacks(refreshWindow)
        packages.clear(); activities.evictAll(); dialogOwners.evictAll()
        recentSelected = null
        activityFallback = null
        // A replaced instance can tear down after its successor connected.
        if (running === this || running == null) { connected = false; running = null }
        foreground = null; hide()
        SocialBlockerRuntime.remove(this)
        SocialBlockerRuntime.reconcile(this)
    }
}
