package com.example.prayer_app.social

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

data class SocialState(val config: SocialConfig, val prayer: PrayerLockState, val accessibility: Boolean) {
    val enforcing get() = config.active && accessibility && prayer.problem == null
    fun blocks(packageName: String?) = enforcing && config.blocks(packageName, prayer)
}

/** One native boundary trigger shared by both system-bound services. No foreground polling. */
object SocialBlockerRuntime {
    val main = Handler(Looper.getMainLooper())
    val worker = Executors.newSingleThreadExecutor()
    private val observers = linkedMapOf<Any, (SocialState) -> Unit>()
    private var generation = 0L
    private var app: Context? = null
    private var boundary: Runnable? = null
    private var receiver: BroadcastReceiver? = null
    var latest: SocialState? = null
        private set

    fun observe(context: Context, owner: Any, changed: (SocialState) -> Unit) {
        app = context.applicationContext
        observers[owner] = changed
        if (receiver == null) {
            val filter = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_ON); addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_USER_PRESENT); addAction(Intent.ACTION_USER_UNLOCKED)
                addAction(Intent.ACTION_TIME_CHANGED); addAction(Intent.ACTION_TIMEZONE_CHANGED)
            }
            receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) { reconcile(context) }
            }.also {
                if (Build.VERSION.SDK_INT >= 33) app!!.registerReceiver(it, filter, Context.RECEIVER_NOT_EXPORTED)
                else app!!.registerReceiver(it, filter)
            }
        }
        reconcile(context)
    }

    fun remove(owner: Any) {
        observers.remove(owner)
        if (observers.isEmpty()) {
            generation++
            boundary?.let(main::removeCallbacks); boundary = null
            receiver?.let { runCatching { app?.unregisterReceiver(it) } }; receiver = null
            app?.let { alarm(it).cancel(pending(it)) }
            latest = null
        }
    }

    fun reconcile(context: Context) {
        val application = context.applicationContext
        main.post {
            // The services own monitoring; a bridge/config/commit call never starts a service illegally.
            if (observers.isEmpty()) return@post
            val revision = ++generation
            val config = SocialBlockerConfig.read(application)
            val accessibility = SocialBlockerConfig.accessibility(application)
            if (!config.active || !accessibility) {
                publish(application, SocialState(config, PrayerLockState(), accessibility))
                return@post
            }
            worker.execute {
                val prayer = PrayerLockRepository.read(application)
                main.post {
                    if (revision != generation) return@post
                    publish(application, SocialState(config, prayer, accessibility))
                    if (prayer.problem != null) {
                        // A busy database can outlast one retry. Recover while monitoring is active,
                        // keeping the existing fail-open policy for unavailable/stale schedules.
                        // A stale schedule is fixed by a commit, which reconciles through
                        // AlarmStore.change, so it only needs an occasional check.
                        val delay = if (prayer.transient) 5_000L else 60_000L
                        boundary = Runnable { reconcile(application) }.also { main.postDelayed(it, delay) }
                    }
                }
            }
        }
    }

    private fun publish(context: Context, state: SocialState) {
        latest = state
        boundary?.let(main::removeCallbacks); boundary = null
        val manager = alarm(context)
        val intent = pending(context)
        manager.cancel(intent)
        state.prayer.boundary?.takeIf { state.enforcing }?.let { at ->
            boundary = Runnable { reconcile(context) }.also {
                main.postDelayed(it, (at - System.currentTimeMillis()).coerceAtLeast(1))
            }
            try {
                if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms())
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
                else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
            } catch (_: SecurityException) {
                // The awake handler and wake broadcasts still re-evaluate if exact access is revoked.
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
            }
        }
        observers.values.toList().forEach { it(state) }
    }

    private fun alarm(context: Context) = context.getSystemService(AlarmManager::class.java)
    private fun pending(context: Context) = PendingIntent.getBroadcast(context, 7019,
        Intent(context, SocialBoundaryReceiver::class.java).setAction("prayer.social.BOUNDARY"),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
}

class SocialBoundaryReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        SocialBlockerRuntime.reconcile(context)
    }
}
