package com.example.prayer_app

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        com.example.prayer_app.alarm.AlarmBridge.notificationPermissionResult(this, requestCode)
    }

    override fun onDestroy() {
        com.example.prayer_app.alarm.AlarmBridge.detachActivity(this)
        super.onDestroy()
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        com.example.prayer_app.alarm.AlarmBridge.install(this, flutterEngine, this)
        com.example.prayer_app.social.SocialBlockerBridge.install(this, flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "prayer_app/device_settings")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getStatus" -> result.success(readSettings())
                        "openSetting" -> {
                            openSetting(call.argument<String>("setting"))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("settings_unavailable", "Android could not open this setting.", null)
                }
            }
    }

    private fun readSettings(): Map<String, Any> {
        val notifications = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val alarms = getSystemService(ALARM_SERVICE) as AlarmManager
        val power = getSystemService(POWER_SERVICE) as PowerManager
        val location = getSystemService(LOCATION_SERVICE) as LocationManager
        val audio = getSystemService(AUDIO_SERVICE) as AudioManager
        val locationEnabled = if (Build.VERSION.SDK_INT >= 28) location.isLocationEnabled else
            location.isProviderEnabled(LocationManager.GPS_PROVIDER) || location.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
        val maxVolume = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM).coerceAtLeast(1)
        return mapOf(
            "locationPermission" to (checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
                checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED),
            "notifications" to com.example.prayer_app.alarm.AlarmRuntime.canNotify(this),
            "displayOverApps" to Settings.canDrawOverlays(this),
            "exactAlarms" to (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()),
            "fullScreenAlarms" to (Build.VERSION.SDK_INT < 34 || notifications.canUseFullScreenIntent()),
            "batteryOptimisation" to (Build.VERSION.SDK_INT < 23 || power.isIgnoringBatteryOptimizations(packageName)),
            "locationServices" to locationEnabled,
            "alarmVolume" to (audio.getStreamVolume(AudioManager.STREAM_ALARM) * 100 / maxVolume),
            "dateTime" to TimeZone.getDefault().id,
            "version" to (packageManager.getPackageInfo(packageName, 0).versionName ?: "")
        )
    }

    private fun appDetails() = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))

    private fun openSetting(setting: String?) {
        val packageUri = Uri.parse("package:$packageName")
        val intent = when (setting) {
            "locationServices" -> Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
            "alarmVolume" -> Intent(Settings.ACTION_SOUND_SETTINGS)
            "dateTime" -> Intent(Settings.ACTION_DATE_SETTINGS)
            "notifications" -> com.example.prayer_app.alarm.AlarmBridge.notificationSettingsIntent(this)
            "exactAlarms" -> if (Build.VERSION.SDK_INT >= 31)
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, packageUri) else appDetails()
            "fullScreenAlarms" -> if (Build.VERSION.SDK_INT >= 34)
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, packageUri) else appDetails()
            "displayOverApps" -> Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, packageUri)
            "batteryOptimisation" -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            "appPermissions" -> appDetails()
            "locationPermission" -> appDetails()
            else -> throw IllegalArgumentException("Unknown device setting")
        }
        // Some manufacturers omit individual settings activities. App details
        // still gives the user a way to manage the application's permissions.
        try {
            startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            startActivity(appDetails())
        }
    }
}
