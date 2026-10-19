package com.example.prayer_app.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import org.json.JSONObject

class AlarmAudioService : Service() {
    companion object {
        const val CHANNEL_ID = "prayer_alarm_delivery"
        private const val NOTIFICATION_ID = 4101
        @Volatile var currentId: Long? = null
        fun stop(context: Context, id: Long) {
            if (currentId == id) context.startService(Intent(context, AlarmAudioService::class.java).setAction("stop").putExtra("id", id))
        }
    }
    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private var wake: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())
    private var deadline: Runnable? = null
    private var generation = 0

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
        return Notification.Action.Builder(null, label, PendingIntent.getBroadcast(this, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "stop") {
            if (intent.getLongExtra("id", 0) == currentId) stopSelf()
            return START_NOT_STICKY
        }
        if (intent?.action == "respond") {
            val id = intent.getLongExtra("id", 0)
            if (id != currentId) return START_NOT_STICKY
            val requestedAt = System.currentTimeMillis()
            val confirm = intent.getBooleanExtra("confirm", false)
            val remindAt = if (confirm) null else {
                val chosen = intent.getLongExtra("remindAt", 0)
                // Missing/stale actions must never silence an alarm with a default delay.
                if (!ReminderChoices.valid(requestedAt, chosen)) return START_NOT_STICKY
                chosen
            }
            silence()
            val mine = ++generation
            AlarmBridge.executor.execute {
                try {
                    val uploads = AlarmRuntime.respond(this, id, remindAt, requestedAt)
                    AlarmRuntime.reconcile(this)
                    AlarmBackground.run(this, uploads, false) {
                        if (generation == mine) stopSelf(startId)
                    }
                } catch (_: Exception) { handler.post { if (generation == mine) stopSelf(startId) } }
            }
            return START_NOT_STICKY
        }
        val row = intent?.getStringExtra("row")?.let { JSONObject(it) } ?: run { stopSelf(); return START_NOT_STICKY }
        val id = row.getLong("id")
        // A gentle follow-up must never interrupt another prayer's active alarm.
        if (row.optBoolean("followup") && currentId != null) return START_NOT_STICKY
        if (currentId == id && player != null) return START_NOT_STICKY
        silence(); generation++; currentId = id
        val followup = row.optBoolean("followup")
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
            .setContentTitle(if (id == AlarmRuntime.TEST_ID) "Test alarm · ${row.getString("prayer_name")}" else row.getString("prayer_name"))
            .setContentText(if (followup) "Your prayer follow-up" else "Time to pray")
            .setCategory(Notification.CATEGORY_ALARM).setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true).setContentIntent(open)
        if (!followup) {
            notification.setFullScreenIntent(open, true)
                .addAction(action(id, "confirm", "I'm praying"))
                .addAction(Notification.Action.Builder(null, "Choose prayer time", chooseReminder).build())
        }
        if (Build.VERSION.SDK_INT >= 29) startForeground(NOTIFICATION_ID, notification.build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        else startForeground(NOTIFICATION_ID, notification.build())
        val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        val audio = getSystemService(AudioManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(attributes).setOnAudioFocusChangeListener { change ->
                    if (change == AudioManager.AUDIOFOCUS_LOSS) silence()
                }.build()
            audio.requestAudioFocus(focus!!)
        }
        fun play(uri: android.net.Uri): Boolean = try {
            val next = MediaPlayer()
            player = next
            next.apply {
                setAudioAttributes(attributes)
                setWakeMode(this@AlarmAudioService, PowerManager.PARTIAL_WAKE_LOCK)
                setDataSource(this@AlarmAudioService, uri)
                isLooping = !followup
                prepare(); start()
            }; true
        } catch (_: Exception) { player?.release(); player = null; false }
        if (!play(PrayerAlarmPreferences.sound(this, prayer))) {
            play(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM))
        }
        wake = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PrayerApp:alarm").apply {
            acquire(if (followup) 8_000 else 10 * 60_000L)
        }
        if (followup) deadline = Runnable { stopSelf() }.also { handler.postDelayed(it, 5_000) }
        else PrayerAlarmPreferences.end(row)?.let { end ->
            deadline = Runnable {
                AlarmBridge.executor.execute { AlarmRuntime.reconcile(this) }
            }.also { handler.postDelayed(it, maxOf(1, end - System.currentTimeMillis())) }
        }
        AlarmRuntime.changed(this)
        AlarmBridge.executor.execute {
            try { AlarmRuntime.reconcile(this) } catch (_: Exception) { }
        }
        AlarmBackground.run(this, intent.getLongArrayExtra("uploads")?.toList() ?: emptyList(), true)
        return START_NOT_STICKY
    }

    private fun silence() {
        deadline?.let { handler.removeCallbacks(it) }; deadline = null
        player?.run { try { stop() } catch (_: Exception) { }; release() }; player = null
        focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }; focus = null
        wake?.let { if (it.isHeld) it.release() }; wake = null
    }
    override fun onDestroy() {
        silence(); currentId = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        AlarmRuntime.changed(this)
        super.onDestroy()
    }
}
