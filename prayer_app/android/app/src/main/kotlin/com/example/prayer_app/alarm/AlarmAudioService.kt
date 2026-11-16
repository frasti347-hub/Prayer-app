package com.example.prayer_app.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import org.json.JSONObject

class AlarmAudioService : Service() {
    companion object {
        const val CHANNEL_ID = "prayer_alarm_delivery"
        private const val NOTIFICATION_ID = 4101
        // Swiping the ringing notification away delays the alarm instead of
        // leaving it ringing with no buttons (Android 14+ allows the swipe).
        const val DISMISS_DELAY = 5 * 60_000L
        private const val DISMISS_END_MARGIN = 30_000L
        @Volatile var currentId: Long? = null
        @Volatile private var currentTestSession: String? = null
        fun stop(context: Context, id: Long) {
            if (currentId == id) context.startService(Intent(context, AlarmAudioService::class.java).setAction("stop")
                .putExtra("id", id).putExtra("testSession", currentTestSession))
        }
    }
    private var playback: AlarmPlayback? = null
    private val handler = Handler(Looper.getMainLooper())
    private var deadline: Runnable? = null
    private var generation = 0
    private var responsePending = false
    private var notification: Notification? = null
    private var windowEnd: Long? = null

    private fun repost() {
        notification?.let { getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, it) }
    }

    /** The delayed time for a swipe, or null when the prayer window is nearly over. */
    private fun dismissedDelay(now: Long): Long? {
        val wanted = now + DISMISS_DELAY
        val end = windowEnd ?: return wanted
        if (wanted < end) return wanted
        return (end - DISMISS_END_MARGIN).takeIf { it > now }
    }

    override fun onBind(intent: Intent?): IBinder? = null
    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= 26) getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Prayer alarms", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Prayer alarms and response controls"
                setSound(null, null); enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
    }

    private fun action(id: Long, kind: String, label: String): Notification.Action {
        val intent = Intent(this, PrayerAlarmReceiver::class.java).setAction(kind)
            .setData(android.net.Uri.parse("prayer-response://$kind/$id")).putExtra("id", id)
            .putExtra("testSession", currentTestSession)
        return Notification.Action.Builder(null, label, PendingIntent.getBroadcast(this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "stop") {
            if (intent.getLongExtra("id", 0) == currentId &&
                (currentId != AlarmRuntime.TEST_ID || intent.getStringExtra("testSession") == currentTestSession)) stopSelf()
            return START_NOT_STICKY
        }
        if (intent?.action == "dismissed") {
            val id = intent.getLongExtra("id", 0)
            if (id != currentId) return START_NOT_STICKY
            // A response is already saving. Keep the buttons in case it fails.
            if (responsePending) { repost(); return START_NOT_STICKY }
            val remindAt = dismissedDelay(System.currentTimeMillis())
            if (remindAt == null) { repost(); return START_NOT_STICKY }
            return onStartCommand(Intent(intent).setAction("respond").putExtra("remindAt", remindAt)
                .putExtra("fromDismiss", true), flags, startId)
        }
        if (intent?.action == "respond") {
            val id = intent.getLongExtra("id", 0)
            val fromDismiss = intent.getBooleanExtra("fromDismiss", false)
            if (id != currentId) return START_NOT_STICKY
            val testSession = intent.getStringExtra("testSession")
            if (id == AlarmRuntime.TEST_ID && testSession != currentTestSession) return START_NOT_STICKY
            if (responsePending) return START_NOT_STICKY
            val requestedAt = System.currentTimeMillis()
            val confirm = intent.getBooleanExtra("confirm", false)
            val remindAt = if (confirm) null else {
                val chosen = intent.getLongExtra("remindAt", 0)
                // Missing/stale actions must never silence an alarm with a default delay.
                if (!ReminderChoices.valid(requestedAt, chosen)) {
                    if (fromDismiss) repost()
                    sendBroadcast(Intent(AlarmRuntime.CHANGED).setPackage(packageName)
                        .putExtra("responseId", id).putExtra("responseError", "That time has passed. Choose a new future time."))
                    return START_NOT_STICKY
                }
                chosen
            }
            responsePending = true
            val mine = generation
            AlarmBridge.executor.execute {
                try {
                    val uploads = AlarmRuntime.respond(this, id, remindAt, requestedAt, testSession)
                    handler.post {
                        if (generation == mine && currentId == id) {
                            silence(); currentId = null
                            AlarmRuntime.changed(this)
                            // A duplicate tap queues a later start, which makes
                            // stopSelf(startId) a no-op and strands the notification.
                            stopSelf()
                        }
                        responsePending = false
                    }
                    runCatching { AlarmRuntime.reconcile(this) }
                    AlarmBackground.run(this, uploads, false)
                } catch (error: Exception) {
                    handler.post {
                        if (generation == mine && currentId == id) {
                            responsePending = false
                            // A failed swipe delay keeps ringing, so give back its buttons.
                            if (fromDismiss) repost()
                            sendBroadcast(Intent(AlarmRuntime.CHANGED).setPackage(packageName)
                                .putExtra("responseId", id).putExtra("responseError",
                                    error.message ?: "Could not save your response. Please try again."))
                        }
                    }
                }
            }
            return START_NOT_STICKY
        }
        val row = intent?.getStringExtra("row")?.let { JSONObject(it) } ?: run { stopSelf(); return START_NOT_STICKY }
        val id = row.getLong("id")
        // Retired pre-upgrade follow-ups must not restart completed prayers.
        if (row.optBoolean("followup")) {
            if (currentId == null) stopSelf(startId)
            return START_NOT_STICKY
        }
        if (id == AlarmRuntime.TEST_ID && !AlarmRuntime.claimTestDelivery(this, row)) {
            if (currentId == null) stopSelf(startId)
            return START_NOT_STICKY
        }
        if (currentId == id && (id != AlarmRuntime.TEST_ID || currentTestSession == row.optString("session")) &&
            playback?.isActive == true && playback?.isPlaying == true) return START_NOT_STICKY
        silence(); generation++; responsePending = false; currentId = id
        currentTestSession = if (id == AlarmRuntime.TEST_ID) row.optString("session") else null
        val open = PendingIntent.getActivity(this, 0, Intent(this, PrayerAlarmActivity::class.java)
            .putExtra("id", id).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        PrayerAlarmPreferences.stopPreview()
        val prayer = row.getString("prayer_name")
        val chooseReminder = PendingIntent.getActivity(this, 0,
            Intent(this, PrayerAlarmActivity::class.java).setAction("chooseReminder")
                .setData(android.net.Uri.parse("prayer-reminder://$id"))
                .putExtra("id", id).putExtra("chooseReminder", true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notification = (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL_ID) else Notification.Builder(this))
            .setSmallIcon(com.example.prayer_app.R.drawable.ic_prayer_alarm)
            .setContentTitle(if (row.optBoolean("standalone")) "Test alarm" else if (id == AlarmRuntime.TEST_ID) "Test alarm · ${row.getString("prayer_name")}" else row.getString("prayer_name"))
            .setContentText("Time to pray")
            .setCategory(Notification.CATEGORY_ALARM).setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true).setContentIntent(open)
            .setDeleteIntent(PendingIntent.getService(this, 0, Intent(this, AlarmAudioService::class.java)
                .setAction("dismissed").setData(android.net.Uri.parse("prayer-dismiss://$id"))
                .putExtra("id", id).putExtra("testSession", currentTestSession),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        run {
            notification.setFullScreenIntent(open, true)
                .addAction(action(id, "confirm", "I'm praying"))
                .addAction(Notification.Action.Builder(null, "Delay", chooseReminder).build())
        }
        val built = notification.build().also { this.notification = it }
        windowEnd = PrayerAlarmPreferences.end(row)
        if (Build.VERSION.SDK_INT >= 29) startForeground(NOTIFICATION_ID, built, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        else startForeground(NOTIFICATION_ID, built)
        playback = AlarmPlayback(this, PrayerAlarmPreferences.sound(this, prayer)).also { it.start() }
        PrayerAlarmPreferences.end(row)?.let { end ->
            deadline = Runnable {
                AlarmBridge.executor.execute { AlarmRuntime.reconcile(this) }
            }.also { handler.postDelayed(it, maxOf(1, end - System.currentTimeMillis())) }
        }
        AlarmRuntime.changed(this)
        AlarmBridge.executor.execute {
            try { AlarmRuntime.reconcile(this) } catch (_: Exception) { }
        }
        AlarmBackground.run(this, intent.getLongArrayExtra("uploads")?.toList() ?: emptyList(), true)
        // Ring now is an explicit debug preview requested from the visible app.
        // Scheduled alarms continue to use Android's full-screen notification policy.
        if (Settings.canDrawOverlays(this) ||
            (id == AlarmRuntime.TEST_ID && row.optBoolean("open_preview") && row.optInt("fire_count") == 1 && AlarmRuntime.isDebug(this))) {
            try {
                startActivity(Intent(this, PrayerAlarmActivity::class.java).putExtra("id", id)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            } catch (_: SecurityException) { /* The alarm notification remains available. */ }
        }
        return START_NOT_STICKY
    }

    private fun silence() {
        notification = null; windowEnd = null
        deadline?.let { handler.removeCallbacks(it) }; deadline = null
        playback?.stop(); playback = null
    }
    override fun onDestroy() {
        silence(); currentId = null; currentTestSession = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        AlarmRuntime.changed(this)
        super.onDestroy()
    }
}
