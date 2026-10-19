package com.example.prayer_app.alarm

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager

/** Playback lasts for the alarm session, independently of the Activity or Dart engine. */
class AlarmPlayback(private val context: Context, private val selectedSound: Uri?) {
    private val handler = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(AudioManager::class.java)
    private val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
    private var player: MediaPlayer? = null
    private var tone: ToneGenerator? = null
    private var focus: AudioFocusRequest? = null
    private var wake: PowerManager.WakeLock? = null
    private var useDefault = false
    var isActive = false
        private set
    val isPlaying: Boolean
        get() = runCatching { player?.isPlaying == true }.getOrDefault(false) || tone != null

    private val monitor = object : Runnable {
        override fun run() {
            if (!isActive) return
            ensurePlayback()
            handler.postDelayed(this, 2_000)
        }
    }

    fun start() {
        if (isActive) return
        isActive = true
        wake = context.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PrayerApp:alarm").apply {
                setReferenceCounted(false)
                // Released by stop(), including response, cutoff, replacement and destruction.
                acquire()
            }
        if (Build.VERSION.SDK_INT >= 26) {
            focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
                .setAudioAttributes(attributes)
                // Ask for callbacks instead of Android automatically ducking the alarm.
                .setWillPauseWhenDucked(true)
                .setOnAudioFocusChangeListener({
                    // Ordinary focus changes must not act as an alarm-dismiss shortcut.
                    // Keep the alarm stream running; Android retains final system control.
                    if (isActive) ensurePlayback()
                }, handler).build()
            audio.requestAudioFocus(focus!!)
        }
        ensurePlayback()
        handler.postDelayed(monitor, 2_000)
    }

    private fun ensurePlayback() {
        if (!isActive) return
        val current = player
        if (current != null) {
            try {
                current.setVolume(1f, 1f)
                if (!current.isPlaying) current.start()
                return
            } catch (_: Exception) {
                releasePlayer()
                useDefault = true
            }
        }
        if (!useDefault && play(selectedSound)) return
        useDefault = true
        if (play(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM))) return
        // A missing/deleted ringtone or failed media decoder must not make the alarm silent.
        if (tone == null) {
            tone = runCatching {
                ToneGenerator(AudioManager.STREAM_ALARM, 100).also {
                    if (!it.startTone(ToneGenerator.TONE_SUP_RINGTONE)) {
                        it.release()
                        error("Could not start backup alarm tone")
                    }
                }
            }.getOrNull()
        }
    }

    private fun play(uri: Uri?): Boolean {
        if (uri == null) return false
        val next = runCatching { MediaPlayer() }.getOrNull() ?: return false
        player = next
        return try {
            next.setAudioAttributes(attributes)
            next.setWakeMode(context, PowerManager.PARTIAL_WAKE_LOCK)
            next.setOnErrorListener { failed, _, _ ->
                if (isActive && player === failed) {
                    releasePlayer()
                    useDefault = true
                }
                true // Recovery is owned by the monitor, not MediaPlayer's completion path.
            }
            next.setOnCompletionListener {
                if (isActive && player === it) ensurePlayback()
            }
            next.setDataSource(context, uri)
            next.isLooping = true
            next.prepare()
            next.start()
            tone?.release(); tone = null
            true
        } catch (_: Exception) {
            releasePlayer()
            false
        }
    }

    private fun releasePlayer() {
        val old = player
        player = null
        runCatching { old?.release() }
    }

    fun stop() {
        isActive = false
        handler.removeCallbacks(monitor)
        releasePlayer()
        tone?.release(); tone = null
        focus?.let { audio.abandonAudioFocusRequest(it) }; focus = null
        wake?.let { if (it.isHeld) it.release() }; wake = null
    }
}
