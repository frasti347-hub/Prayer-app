package app.praymate.social

import android.content.ComponentName
import android.media.session.MediaController
import android.media.session.MediaSession
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.SystemClock
import android.service.notification.NotificationListenerService

/** Notification bodies are never read or dismissed. Access is used only for media controllers. */
class PrayerMediaListener : NotificationListenerService() {
    companion object {
        @Volatile var connected = false; private set
        @Volatile var problem: String? = null; private set
    }
    private data class Watched(val controller: MediaController, val callback: MediaController.Callback)
    private val sessions = linkedMapOf<MediaSession.Token, Watched>()
    private val lastPause = mutableMapOf<MediaSession.Token, Long>()
    private val retries = mutableMapOf<MediaSession.Token, Runnable>()
    private var listening = false
    private val manager get() = getSystemService(MediaSessionManager::class.java)
    private val component get() = ComponentName(this, PrayerMediaListener::class.java)
    private val listener = MediaSessionManager.OnActiveSessionsChangedListener { update(it.orEmpty()) }

    override fun onListenerConnected() {
        connected = true
        SocialBlockerRuntime.observe(this, this) { state ->
            if (state.config.active && state.accessibility && SocialBlockerConfig.audioAccess(this)) {
                try {
                    if (!listening) {
                        manager.addOnActiveSessionsChangedListener(listener, component, SocialBlockerRuntime.main)
                        listening = true
                        update(manager.getActiveSessions(component))
                    }
                    pauseSelected(state)
                } catch (_: SecurityException) {
                    stopWatching(); problem = "Notification Access is unavailable; supported audio cannot be paused."
                }
            } else { stopWatching(); problem = null }
        }
    }

    private fun update(controllers: List<MediaController>) {
        val tokens = controllers.map { it.sessionToken }.toSet()
        sessions.keys.filter { it !in tokens }.forEach { token ->
            sessions.remove(token)?.let { it.controller.unregisterCallback(it.callback) }
            lastPause.remove(token)
            retries.remove(token)?.let(SocialBlockerRuntime.main::removeCallbacks)
        }
        controllers.forEach { controller ->
            if (controller.sessionToken !in sessions) {
                val callback = object : MediaController.Callback() {
                    override fun onPlaybackStateChanged(state: PlaybackState?) { SocialBlockerRuntime.reconcile(this@PrayerMediaListener) }
                    override fun onSessionDestroyed() {
                        sessions.remove(controller.sessionToken)?.let { it.controller.unregisterCallback(it.callback) }
                        lastPause.remove(controller.sessionToken)
                        retries.remove(controller.sessionToken)?.let(SocialBlockerRuntime.main::removeCallbacks)
                        SocialBlockerRuntime.reconcile(this@PrayerMediaListener)
                    }
                }
                controller.registerCallback(callback, SocialBlockerRuntime.main)
                sessions[controller.sessionToken] = Watched(controller, callback)
            }
        }
        SocialBlockerRuntime.reconcile(this)
    }

    private fun pauseSelected(state: SocialState) {
        problem = null
        for ((token, watched) in sessions) {
            val controller = watched.controller
            if (!state.blocks(controller.packageName)) continue
            val playback = controller.playbackState ?: continue
            if (!isPlaying(playback.state)) continue
            if (playback.actions and (PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE) == 0L) {
                problem = "${SocialBlockerConfig.nameFor(this, controller.packageName)} does not expose a pause control."
                continue
            }
            val now = SystemClock.elapsedRealtime()
            val remaining = 500 - (now - (lastPause[token] ?: -1000L))
            if (remaining > 0) {
                if (token !in retries) {
                    val retry = Runnable {
                        retries.remove(token)
                        if (connected && token in sessions) SocialBlockerRuntime.reconcile(this)
                    }
                    retries[token] = retry
                    SocialBlockerRuntime.main.postDelayed(retry, remaining)
                }
                continue
            }
            lastPause[token] = now
            try {
                controller.transportControls.pause()
                // One diagnostic check per pause; never automatically resumes or polls playback.
                SocialBlockerRuntime.main.postDelayed({
                    if (connected && SocialBlockerRuntime.latest?.blocks(controller.packageName) == true &&
                        controller.playbackState?.state?.let(::isPlaying) == true)
                        problem = "${SocialBlockerConfig.nameFor(this, controller.packageName)} did not pause its media session."
                }, 750)
            } catch (_: Exception) {
                problem = "${SocialBlockerConfig.nameFor(this, controller.packageName)} could not pause its media session."
            }
        }
    }

    private fun isPlaying(state: Int) = state in listOf(PlaybackState.STATE_PLAYING,
        PlaybackState.STATE_BUFFERING, PlaybackState.STATE_CONNECTING, PlaybackState.STATE_FAST_FORWARDING,
        PlaybackState.STATE_REWINDING, PlaybackState.STATE_SKIPPING_TO_NEXT, PlaybackState.STATE_SKIPPING_TO_PREVIOUS)

    private fun stopWatching() {
        if (listening) runCatching { manager.removeOnActiveSessionsChangedListener(listener) }
        listening = false
        sessions.values.forEach { runCatching { it.controller.unregisterCallback(it.callback) } }
        sessions.clear(); lastPause.clear()
        retries.values.forEach(SocialBlockerRuntime.main::removeCallbacks)
        retries.clear()
    }
    override fun onListenerDisconnected() { teardown(); super.onListenerDisconnected() }
    override fun onDestroy() { teardown(); super.onDestroy() }
    private fun teardown() {
        connected = false; problem = null; stopWatching(); SocialBlockerRuntime.remove(this)
    }
}
