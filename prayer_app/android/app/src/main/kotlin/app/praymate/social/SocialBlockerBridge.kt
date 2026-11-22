package app.praymate.social

import android.app.Activity
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

object SocialBlockerBridge {
    /** Icon rendering is slow, so it never delays the blocker's own worker. */
    private val apps = Executors.newSingleThreadExecutor()

    fun install(activity: Activity, engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "prayer_app/social_blocker")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "openAccessibility", "openNotificationAccess" -> {
                            activity.startActivity(Intent(if (call.method == "openAccessibility")
                                Settings.ACTION_ACCESSIBILITY_SETTINGS else Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                            result.success(null)
                        }
                        "releaseAccessibility" -> result.success(PrayerAccessibilityService.release())
                        "listApps", "getIcons" -> {
                            apps.execute {
                                try {
                                    val value: Any = if (call.method == "listApps") {
                                        SocialBlockerConfig.blockable(activity).map { id ->
                                            mapOf("package" to id, "name" to (SocialBlockerConfig.label(activity, id) ?: id),
                                                "icon" to SocialBlockerConfig.icon(activity, id))
                                        }.sortedBy { (it["name"] as String).lowercase() }
                                    } else {
                                        requireNotNull(call.argument<List<String>>("packages"))
                                            .mapNotNull { id -> SocialBlockerConfig.icon(activity, id)?.let { id to it } }.toMap()
                                    }
                                    SocialBlockerRuntime.main.post { result.success(value) }
                                } catch (_: Throwable) {
                                    SocialBlockerRuntime.main.post {
                                        result.error("social_blocker_unavailable", "Could not list your apps. Please retry.", null)
                                    }
                                }
                            }
                        }
                        "getStatus", "setEnabled", "setApp", "addApp", "removeApp" -> {
                            SocialBlockerRuntime.worker.execute {
                                try {
                                    when (call.method) {
                                        "setEnabled" -> SocialBlockerConfig.setEnabled(activity,
                                            requireNotNull(call.argument<Boolean>("enabled")))
                                        "setApp" -> SocialBlockerConfig.setApp(activity,
                                            requireNotNull(call.argument<String>("package")),
                                            requireNotNull(call.argument<Boolean>("enabled")))
                                        "addApp" -> SocialBlockerConfig.addApp(activity,
                                            requireNotNull(call.argument<String>("package")))
                                        "removeApp" -> SocialBlockerConfig.removeApp(activity,
                                            requireNotNull(call.argument<String>("package")))
                                    }
                                    val config = SocialBlockerConfig.read(activity)
                                    val accessibility = SocialBlockerConfig.accessibility(activity)
                                    val audio = SocialBlockerConfig.audioAccess(activity)
                                    val prayer = PrayerLockRepository.read(activity)
                                    val status = mapOf(
                                        "enabled" to config.enabled,
                                        "accessibility" to accessibility,
                                        "audioAccess" to audio,
                                        "serviceRunning" to PrayerAccessibilityService.connected,
                                        "prayer" to prayer.prayer,
                                        // After sunrise no prayer window is open until Dhuhr.
                                        "betweenPrayers" to (prayer.prayer == null && prayer.problem == null && prayer.boundary != null),
                                        "blocked" to (config.active && accessibility && PrayerAccessibilityService.connected && prayer.blocked),
                                        "problem" to when {
                                            !config.active -> null
                                            !accessibility -> "Enable Accessibility access to block selected apps."
                                            !PrayerAccessibilityService.connected -> "Accessibility is reconnecting. Reopen its settings if this continues."
                                            prayer.problem != null -> prayer.problem
                                            !audio -> "Enable Notification Access to pause supported audio."
                                            !PrayerMediaListener.connected -> "Audio control is reconnecting."
                                            else -> PrayerMediaListener.problem
                                        },
                                        "apps" to SocialBlockerConfig.apps.map { (id, name) -> mapOf(
                                            "package" to id, "name" to name, "enabled" to (id in config.selected),
                                            "installed" to SocialBlockerConfig.packagesFor(id).any { variant ->
                                                SocialBlockerConfig.installed(activity, variant) }) } +
                                            SocialBlockerConfig.customApps(activity).map { id -> mapOf(
                                                "package" to id, "name" to SocialBlockerConfig.customName(activity, id),
                                                "enabled" to (id in config.selected), "custom" to true,
                                                "installed" to SocialBlockerConfig.installed(activity, id)) }
                                    )
                                    SocialBlockerRuntime.reconcile(activity)
                                    SocialBlockerRuntime.main.post { result.success(status) }
                                } catch (_: Exception) {
                                    SocialBlockerRuntime.main.post {
                                        result.error("social_blocker_unavailable", "Could not update prayer focus. Please retry.", null)
                                    }
                                }
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("social_blocker_unavailable", "Android could not open this setting.", null)
                }
            }
    }
}
