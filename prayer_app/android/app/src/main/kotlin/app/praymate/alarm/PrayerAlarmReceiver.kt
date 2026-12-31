package app.praymate.alarm

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build

class PrayerAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        AlarmBridge.executor.execute {
            try {
                when (intent.action) {
                    "confirm" -> {
                        val id = intent.getLongExtra("id", 0)
                        val action = Intent(context, AlarmAudioService::class.java).setAction("respond")
                            .putExtra("id", id).putExtra("confirm", true)
                            .putExtra("testSession", intent.getStringExtra("testSession"))
                        // Notification and activity response actions are user initiated.
                        context.startService(action)
                    }
                    "prayer.alarm.FIRE" -> {
                        if (!AlarmRuntime.canNotify(context)) {
                            val registered = org.json.JSONObject(AlarmStore.prefs(context).getString("registered", "{}"))
                            registered.remove(intent.getStringExtra("key") ?: "")
                            AlarmStore.prefs(context).edit().putString("registered", registered.toString())
                                .putString("error", "Allow prayer alarm notifications in Settings.").commit()
                            return@execute
                        }
                        val (row, uploads) = AlarmRuntime.fire(context, intent.getStringExtra("key") ?: "", intent.getLongExtra("due", 0))
                        if (row != null) {
                            val service = Intent(context, AlarmAudioService::class.java)
                                .putExtra("row", row.toString()).putExtra("uploads", uploads.toLongArray())
                            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(service) else context.startService(service)
                            AlarmRuntime.deliverySucceeded(context, intent.getStringExtra("key") ?: "")
                        } else if (AlarmStore.unlocked(context)) AlarmBackground.run(context, uploads, true)
                    }
                    else -> {
                        // Android has discarded alarms on boot/update; force a fresh registration.
                        if (intent.action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_LOCKED_BOOT_COMPLETED,
                                Intent.ACTION_MY_PACKAGE_REPLACED, AlarmManagerPermissionAction))
                            AlarmStore.prefs(context).edit().putString("registered", "{}").commit()
                        val uploads = AlarmRuntime.reconcile(context)
                        if (AlarmStore.unlocked(context)) RenewalJob.schedule(context, uploads)
                    }
                }
            } catch (_: Exception) {
                // A failed delivery must not wait for the app to be opened.
                val retried = intent.action == "prayer.alarm.FIRE" && runCatching {
                    AlarmRuntime.retryDelivery(context, intent.getStringExtra("key") ?: "", intent.getLongExtra("due", 0))
                }.getOrDefault(false)
                if (!retried) AlarmStore.prefs(context).edit()
                    .putString("error", "Could not restore prayer alarms. Open Praymate to retry.").commit()
                AlarmRuntime.changed(context)
            } finally { pending.finish() }
        }
    }
    companion object { const val AlarmManagerPermissionAction = "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED" }
}

/** Renews locally calculated schedules. It never retries failed history uploads. */
class RenewalJob : JobService() {
    companion object {
        private const val ALARMS = 4102
        const val WIDGETS = 4103
        fun schedule(context: Context, uploads: List<Long> = emptyList(), id: Int = ALARMS) {
            context.getSystemService(JobScheduler::class.java).schedule(JobInfo.Builder(id, ComponentName(context, RenewalJob::class.java))
                .setExtras(android.os.PersistableBundle().apply { putLongArray("uploads", uploads.toLongArray()) })
                .setMinimumLatency(1_000).setOverrideDeadline(60_000).build())
        }
    }
    override fun onStartJob(params: JobParameters): Boolean {
        AlarmBackground.run(this, params.extras.getLongArray("uploads")?.toList() ?: emptyList(), true) { jobFinished(params, false) }
        return true
    }
    override fun onStopJob(params: JobParameters) = false
}
