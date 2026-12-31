package app.praymate.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.os.Bundle
import android.text.format.DateFormat
import android.util.Log
import android.widget.RemoteViews
import app.praymate.MainActivity
import app.praymate.R
import app.praymate.alarm.AlarmAccount
import app.praymate.alarm.AlarmRuntime
import app.praymate.alarm.AlarmStore
import app.praymate.alarm.RenewalJob
import java.util.Date
import java.util.concurrent.Executors
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** Draws every placed widget from the saved prayers, then waits for the next change. */
object PrayerWidgets {
    const val OPEN_TODAY = "app.praymate.OPEN_TODAY"
    const val TICK = "app.praymate.WIDGET_TICK"
    private const val TAG = "PrayerWidgets"
    private const val RETRY = 60_000L
    private const val INEXACT_WINDOW = 10 * 60_000L
    private const val RENEW_BEFORE = 3 * 86_400_000L
    private const val RENEW_EVERY = 12 * 3_600_000L
    private const val MAX_WIDTH_PX = 1400

    private val executor = Executors.newSingleThreadExecutor()
    private val waiting = mutableListOf<() -> Unit>()
    private val providers = mapOf(
        WidgetSize.SMALL to NextPrayerWidget::class.java,
        WidgetSize.WIDE to TodayPrayersWidget::class.java,
    )

    /**
     * Returns at once, so an alarm never waits for a drawing. The broadcast keeps
     * the process alive until the drawing ends, even after the caller finishes.
     */
    fun refresh(context: Context) =
        context.sendBroadcast(Intent(context, NextPrayerWidget::class.java).setAction(TICK))

    /** Runs [done] after drawing. Requests that arrive before a drawing starts share it. */
    internal fun draw(context: Context, done: () -> Unit) {
        synchronized(waiting) { waiting += done; if (waiting.size > 1) return }
        executor.execute {
            val finished = synchronized(waiting) { waiting.toList().also { waiting.clear() } }
            try { update(context) } finally { finished.forEach { it() } }
        }
    }

    private fun update(context: Context) {
        try {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val placed = providers.mapValues { (_, provider) -> manager.getAppWidgetIds(ComponentName(context, provider)) }
            if (placed.values.all { it.isEmpty() }) return waitUntil(context, null)
            // Before the first unlock the saved prayers cannot be read. The
            // alarm receiver refreshes again once the phone is unlocked.
            if (!AlarmStore.unlocked(context)) return
            val now = System.currentTimeMillis()
            val saved = saved(context, now)
            val state = WidgetState.at(now, saved, AlarmAccount.user(context))
            val art = PrayerWidgetArt(context)
            placed.forEach { (size, ids) -> ids.forEach { id ->
                try {
                    manager.updateAppWidget(id, views(context, manager, id, art, state, size))
                } catch (error: Throwable) {
                    // Running out of memory here must not end the process, which
                    // can be ringing an alarm. The other widgets still update.
                    Log.w(TAG, "Could not draw a widget", error)
                }
            } }
            waitUntil(context, (state as? WidgetState.Times)?.changesAt)
            if (saved.isNotEmpty() && saved.maxOf { it.time } < now + RENEW_BEFORE) renew(context, now)
        } catch (error: Throwable) {
            // The widget keeps its last picture, for example while the app upgrades the database.
            Log.w(TAG, "Could not update the widgets", error)
            runCatching { waitUntil(context, System.currentTimeMillis() + RETRY) }
        }
    }

    /** Recent prayers, and always the last one, so old times still count as expired. */
    internal fun saved(context: Context, now: Long): List<SavedPrayer> {
        val file = context.getDatabasePath("prayer_app.db")
        if (!file.exists()) return emptyList()
        return SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            db.rawQuery("PRAGMA busy_timeout=5000", null).use { it.moveToFirst() }
            db.rawQuery("""SELECT s.date, s.prayer_name, s.effective_time, s.sunrise_time,
                    i.status, i.response_bucket, i.history_user_id
                FROM prayer_schedule s
                LEFT JOIN prayer_instances i ON i.date=s.date AND i.prayer_name=s.prayer_name
                WHERE s.effective_time>=? OR s.effective_time=(SELECT MAX(effective_time) FROM prayer_schedule)""", arrayOf((now - 2 * 86_400_000L).toString())).use { row ->
                buildList {
                    while (row.moveToNext()) add(SavedPrayer(
                        date = row.getString(0), name = row.getString(1), time = row.getLong(2),
                        sunrise = if (row.isNull(3)) null else row.getLong(3),
                        status = row.getString(4) ?: "pending", bucket = row.getString(5), owner = row.getString(6)))
                }
            }
        }
    }

    private fun views(context: Context, manager: AppWidgetManager, id: Int, art: PrayerWidgetArt, state: WidgetState, size: WidgetSize): RemoteViews {
        val options = manager.getAppWidgetOptions(id)
        fun dp(key: String, fallback: Float) = options.getInt(key).takeIf { it > 0 }?.toFloat() ?: fallback
        val description = describe(context, state, size)
        fun views(width: Float, height: Float): RemoteViews {
            val screen = context.resources.displayMetrics
            // Android rejects widgets holding more than 1.5 screens of pixels.
            // The two orientations share that, so each gets at most 0.7.
            val density = min(min(screen.density, MAX_WIDTH_PX / width),
                sqrt(.7f * screen.widthPixels * screen.heightPixels / (width * height)))
            val corner = if (Build.VERSION.SDK_INT >= 31)
                context.resources.getDimension(android.R.dimen.system_app_widget_background_radius) / context.resources.displayMetrics.density
                else 28f
            return RemoteViews(context.packageName, R.layout.prayer_widget).apply {
                setImageViewBitmap(R.id.prayer_widget, art.draw(state, size,
                    (width * density).roundToInt(), (height * density).roundToInt(), corner * density))
                setContentDescription(R.id.prayer_widget, description)
                setOnClickPendingIntent(R.id.prayer_widget, openToday(context))
            }
        }
        // Launchers report portrait as the narrow, tall pair and landscape as the other.
        val portrait = dp(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, size.width) to dp(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, size.height)
        val landscape = dp(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, size.width) to dp(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, size.height)
        val upright = views(portrait.first, portrait.second)
        return if (portrait == landscape) upright else RemoteViews(views(landscape.first, landscape.second), upright)
    }

    /** The picture's text, for screen readers. */
    internal fun describe(context: Context, state: WidgetState, size: WidgetSize): String {
        if (state !is WidgetState.Times) {
            val expired = (state as WidgetState.NoTimes).expired
            return context.getString(if (expired) R.string.prayer_widget_out_of_date else R.string.prayer_widget_no_times) + ". " +
                context.getString(if (expired) R.string.prayer_widget_expired else R.string.prayer_widget_no_location).replace('\n', ' ')
        }
        val format = DateFormat.getTimeFormat(context)
        val next = context.getString(R.string.prayer_widget_next, state.next.name, format.format(Date(state.next.time)))
        if (size == WidgetSize.SMALL) return next
        return next + state.today.filter { it.time != null }.joinToString("") { prayer ->
            val mark = when (prayer.mark) {
                Mark.PRAYED -> R.string.prayer_widget_prayed
                Mark.MISSED -> R.string.prayer_widget_missed
                Mark.UNANSWERED -> R.string.prayer_widget_unanswered
                Mark.UPCOMING, null -> null
            }
            " ${prayer.name} ${format.format(Date(prayer.time!!))}" + (mark?.let { ", " + context.getString(it) } ?: "") + "."
        }
    }

    private fun openToday(context: Context): PendingIntent = PendingIntent.getActivity(context, 0,
        Intent(context, MainActivity::class.java).setAction(OPEN_TODAY)
            // Reuses the open app even when a settings page covers it.
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /**
     * One alarm at a time. It does not wake a sleeping phone: Android delivers
     * it when the screen next turns on, which is when the widget can be seen.
     */
    private fun waitUntil(context: Context, at: Long?) {
        val manager = context.getSystemService(AlarmManager::class.java)
        val tick = PendingIntent.getBroadcast(context, 0, Intent(context, NextPrayerWidget::class.java).setAction(TICK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (at == null) return manager.cancel(tick)
        try {
            if (AlarmRuntime.canSchedule(context)) return manager.setExact(AlarmManager.RTC, at, tick)
        } catch (_: SecurityException) {
            // Exact alarm access was turned off between the check and the call.
        }
        manager.setWindow(AlarmManager.RTC, at, INEXACT_WINDOW, tick)
    }

    /**
     * Prayer alarms normally keep a week of times saved. With every alarm off,
     * or signed out, nothing else would, so the widget asks for the renewal.
     */
    private fun renew(context: Context, now: Long) {
        val preferences = context.getSharedPreferences("prayer_widgets", Context.MODE_PRIVATE)
        if (now - preferences.getLong("renewed_at", 0) in 0 until RENEW_EVERY) return
        preferences.edit().putLong("renewed_at", now).apply()
        // Its own job, because the alarms' job can carry outcomes to upload.
        RenewalJob.schedule(context, id = RenewalJob.WIDGETS)
    }
}

abstract class PrayerWidgetProvider : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == PrayerWidgets.TICK) refresh(context) else super.onReceive(context, intent)
    }
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) = refresh(context)
    override fun onDisabled(context: Context) = refresh(context)

    private fun refresh(context: Context) {
        val pending = goAsync()
        PrayerWidgets.draw(context) { pending.finish() }
    }
}

class NextPrayerWidget : PrayerWidgetProvider()
class TodayPrayersWidget : PrayerWidgetProvider()
