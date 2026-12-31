package app.praymate.alarm

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

object AlarmBridge {
    val executor = Executors.newSingleThreadExecutor()
    private var testUnlocked = false
    private var notificationResult: MethodChannel.Result? = null
    private var notificationActivity: Activity? = null
    private const val NOTIFICATION_REQUEST = 4101

    fun notificationSettingsIntent(context: Context): Intent {
        val manager = context.getSystemService(NotificationManager::class.java)
        val blockedChannel = Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(AlarmAudioService.CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE
        return when {
            blockedChannel -> Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .putExtra(Settings.EXTRA_CHANNEL_ID, AlarmAudioService.CHANNEL_ID)
            Build.VERSION.SDK_INT >= 26 -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
        }
    }

    fun notificationPermissionResult(activity: Activity, requestCode: Int) {
        if (requestCode != NOTIFICATION_REQUEST || notificationActivity !== activity) return
        val result = notificationResult
        notificationResult = null; notificationActivity = null
        result?.success(null)
    }

    fun detachActivity(activity: Activity) {
        if (notificationActivity !== activity) return
        notificationResult?.error("permission_cancelled", "Permission request was closed. Please try again.", null)
        notificationResult = null; notificationActivity = null
    }
    fun install(context: Context, engine: FlutterEngine, activity: Activity?) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, AlarmRuntime.CHANNEL)
        val main = Handler(Looper.getMainLooper())
        channel.setMethodCallHandler { call, result ->
            if (call.method == "requestNotifications") {
                if (activity == null) {
                    result.error("activity_required", "Open the app to enable notifications.", null)
                    return@setMethodCallHandler
                }
                try {
                    val preferences = context.getSharedPreferences("prayer_notification_permissions", Context.MODE_PRIVATE)
                    val granted = Build.VERSION.SDK_INT < 33 ||
                        activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                    val manager = context.getSystemService(NotificationManager::class.java)
                    val blocked = Build.VERSION.SDK_INT >= 26 &&
                        manager.getNotificationChannel(AlarmAudioService.CHANNEL_ID)?.importance == NotificationManager.IMPORTANCE_NONE
                    if (NotificationPermissionPolicy.shouldRequest(Build.VERSION.SDK_INT, granted,
                            preferences.getBoolean("requested", false), blocked)) {
                        if (notificationResult != null) {
                            result.error("permission_in_progress", "A notification request is already open.", null)
                        } else {
                            notificationResult = result; notificationActivity = activity
                            preferences.edit().putBoolean("requested", true).apply()
                            // Complete the Flutter call after the user's choice, not when the dialog opens.
                            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
                        }
                    } else {
                        activity.startActivity(notificationSettingsIntent(context))
                        result.success(null)
                    }
                } catch (_: Exception) {
                    notificationResult = null; notificationActivity = null
                    result.error("notification_settings_unavailable", "Could not open notification settings. Please try again.", null)
                }
                return@setMethodCallHandler
            }
            executor.execute {
                try {
                    PrayerAlarmPreferences.removeLegacyDefaults(context)
                    val value: Any? = when (call.method) {
                        "flush" -> { AlarmStore.change(context) { }; null }
                        "syncUser" -> {
                            // Signing in or out schedules or cancels every prayer alarm and
                            // starts or ends app blocking, even if the alarm store cannot open.
                            val changed = AlarmAccount.sync(context, call.argument<String>("user"))
                            // Another account can replace this one without a sign-out between.
                            app.praymate.widget.PrayerWidgets.refresh(context)
                            if (changed) {
                                app.praymate.social.SocialBlockerRuntime.reconcile(context)
                                AlarmRuntime.reconcile(context)
                            } else emptyList<Long>()
                        }
                        "currentUser" -> AlarmAccount.user(context)
                        "refreshWidgets" -> { app.praymate.widget.PrayerWidgets.refresh(context); null }
                        "reconcile" -> AlarmRuntime.reconcile(context)
                        "overview" -> AlarmRuntime.overview(context)
                        "prayerAlarmPreferences" -> AlarmRules.prayers.map {
                            PrayerAlarmPreferences.get(context, it).asMap(it)
                        }
                        "savePrayerAlarm" -> {
                            val prayer = call.argument<String>("prayer")!!
                            PrayerAlarmPreferences.save(context, prayer, PrayerAlarmPreference(
                                enabled = call.argument<Boolean>("enabled") ?: true,
                                offset = call.argument<Int>("offset") ?: 0,
                                ringtone = call.argument<String>("ringtone") ?: ""))
                            AlarmRuntime.reconcile(context)
                        }
                        "prayNow" -> {
                            val logged = AlarmRuntime.prayNow(context, call.argument<Number>("id")!!.toLong())
                            // Confirmed rows are not desired, so this cancels the queued alarm.
                            // If it fails, fire() still skips the confirmed row.
                            logged + (runCatching { AlarmRuntime.reconcile(context) }.getOrNull() ?: emptyList())
                        }
                        "ringtones" -> PrayerAlarmPreferences.ringtones(context)
                        "previewRingtone" -> { PrayerAlarmPreferences.preview(context, call.argument<String>("uri") ?: ""); null }
                        "stopRingtonePreview" -> { PrayerAlarmPreferences.stopPreview(); null }
                        "status" -> {
                            val manager = context.getSystemService(NotificationManager::class.java)
                            mapOf("exact" to AlarmRuntime.canSchedule(context), "notifications" to AlarmRuntime.canNotify(context),
                                "fullScreen" to (Build.VERSION.SDK_INT < 34 || manager.canUseFullScreenIntent()),
                                "overlay" to Settings.canDrawOverlays(context),
                                "error" to AlarmStore.prefs(context).getString("error", null),
                                "scheduled" to org.json.JSONObject(AlarmStore.prefs(context).getString("registered", "{}"))
                                    .keys().asSequence().count { it.startsWith("prayer/") })
                        }
                        "unlockTests" -> { check(AlarmRuntime.isDebug(context)); testUnlocked = true; null }
                        "debugAlarmStatus" -> AlarmRuntime.debugAlarmStatus(context)
                        "scheduleDebugAlarm" -> {
                            AlarmRuntime.scheduleDebugAlarm(context, call.argument<Number>("at")!!.toLong()); null
                        }
                        "ringDebugAlarm" -> {
                            AlarmRuntime.ringDebugAlarm(context); null
                        }
                        "cancelDebugAlarm" -> { AlarmRuntime.checkTestCanBeReplaced(context); AlarmRuntime.cancelTest(context); null }
                        "lockTests" -> { testUnlocked = false; null }
                        "scheduleTest", "cancelTest", "recordTest", "clearTests" -> {
                            check(AlarmRuntime.isDebug(context) && testUnlocked) { "Unlock test tools first" }
                            when (call.method) {
                                "scheduleTest" -> {
                                    check(AlarmRuntime.canSchedule(context) && AlarmRuntime.canNotify(context)) { "Allow notifications and exact alarms first" }
                                    AlarmRuntime.scheduleTest(context, call.argument<String>("prayer")!!,
                                        call.argument<String>("date")!!, call.argument<Int>("seconds") ?: 10)
                                }
                                "cancelTest" -> { AlarmRuntime.checkTestCanBeReplaced(context); AlarmRuntime.cancelTest(context) }
                                "recordTest" -> AlarmStore.writeTest(context, call.argument<String>("date")!!,
                                    call.argument<String>("prayer")!!, call.argument<String>("bucket"))
                                "clearTests" -> {
                                    AlarmRuntime.checkTestCanBeReplaced(context)
                                    AlarmRuntime.cancelTest(context)
                                    val file = context.getDatabasePath("prayer_app.db")
                                    android.database.sqlite.SQLiteDatabase.openDatabase(file.path, null, 0).use { it.delete("prayer_test_records", null, null) }
                                }
                            }; null
                        }
                        else -> throw IllegalArgumentException("Unknown alarm operation")
                    }
                    main.post { result.success(value) }
                } catch (error: Exception) {
                    if (call.method in listOf("flush", "reconcile"))
                        AlarmStore.prefs(context).edit().putString("error", "Could not prepare prayer alarms. Open Settings to retry.").commit()
                    main.post { result.error("alarm_unavailable", error.message ?: "Could not update alarms", null) }
                }
            }
        }
    }
}
