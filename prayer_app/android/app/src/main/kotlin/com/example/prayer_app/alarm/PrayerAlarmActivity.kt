package com.example.prayer_app.alarm

import android.animation.ValueAnimator
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.text.format.DateFormat
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.animation.PathInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.NumberPicker
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import com.example.prayer_app.R
import io.flutter.FlutterInjector
import org.json.JSONObject
import java.util.Date

class PrayerAlarmActivity : Activity() {
    private sealed class Outcome {
        object Logged : Outcome()
        data class Delayed(val minutes: Int, val remindAt: Long) : Outcome()
    }

    private var id = 0L
    private var testSession: String? = null
    private var responding = false
    private var outcome: Outcome? = null
    private var accepted = false
    private var respondedAt = 0L
    private var ringAnimator: ValueAnimator? = null
    private var keepAlarmOpen: OnBackInvokedCallback? = null
    private val handler = Handler(Looper.getMainLooper())

    private lateinit var row: JSONObject
    private lateinit var prayerName: String
    private lateinit var alarmPane: LinearLayout
    private lateinit var delayPane: LinearLayout
    private lateinit var delayedPane: LinearLayout
    private lateinit var prayRing: FrameLayout
    private lateinit var prayText: TextView
    private lateinit var prayMark: StatusMark
    private lateinit var delayButton: TextView
    private lateinit var loggedCaption: TextView
    private lateinit var picker: NumberPicker
    private lateinit var ringsAgain: TextView
    private lateinit var delayError: TextView
    private lateinit var delayedTitle: TextView
    private lateinit var delayedCaption: TextView
    private lateinit var clock: ClockMark

    private val backdrop = Color.rgb(53, 56, 66)
    private val cream = Color.rgb(242, 238, 232)
    private val gold = Color.rgb(216, 180, 126)
    private val secondary = Color.rgb(169, 172, 184)
    private val raised = Color.rgb(71, 75, 90)
    private val sage = Color.rgb(164, 172, 166)
    private val tan = Color.rgb(188, 166, 132)
    private val onPill = Color.rgb(43, 46, 58)
    private val errorColor = Color.rgb(240, 164, 155)
    private val ease = PathInterpolator(.2f, 0f, 0f, 1f)

    // Reuse Flutter's bundled fonts rather than shipping native copies.
    private val regularFont by lazy { bundledFont("Outfit-Regular") }
    private val mediumFont by lazy { bundledFont("Outfit-Medium") }
    private val serifFont by lazy { bundledFont("Fraunces-SemiBold") }
    private fun bundledFont(name: String): Typeface = Typeface.createFromAsset(
        assets,
        FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("assets/fonts/$name.ttf"),
    )

    private val changed = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.getLongExtra("responseId", 0) == id && intent.hasExtra("responseError")) {
                failed(intent.getStringExtra("responseError") ?: "Could not save your response. Try again.")
            }
            checkCurrent()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) {
            keepAlarmOpen = OnBackInvokedCallback { }
            onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, keepAlarmOpen!!)
        }
        if (Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(true); setTurnScreenOn(true) }
        else window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = backdrop; window.navigationBarColor = backdrop
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(changed, IntentFilter(AlarmRuntime.CHANGED), RECEIVER_NOT_EXPORTED)
        else registerReceiver(changed, IntentFilter(AlarmRuntime.CHANGED))
        showAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); setIntent(intent); showAlarm(intent) }
    override fun onResume() { super.onResume(); checkCurrent() }
    @Deprecated("The ringing alarm is completed or delayed, never dismissed with Back")
    override fun onBackPressed() { }
    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= 33) keepAlarmOpen?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
        handler.removeCallbacksAndMessages(null)
        unregisterReceiver(changed); super.onDestroy()
    }

    /** The service clears currentId once it has saved this alarm's response. */
    private fun checkCurrent() {
        if (AlarmAudioService.currentId == id || isFinishing) return
        if (outcome == null) finish() else accept()
    }

    private fun showAlarm(intent: Intent) {
        handler.removeCallbacksAndMessages(null)
        id = intent.getLongExtra("id", 0)
        responding = false; outcome = null; accepted = false
        val found = if (id == AlarmRuntime.TEST_ID) AlarmRuntime.test(this) else AlarmStore.change(this) { rows ->
            rows.firstOrNull { it.getLong("id") == id && it.getString("status") == "firing" }
        }
        if (found == null) { finish(); return }
        row = found
        testSession = if (id == AlarmRuntime.TEST_ID) row.optString("session") else null
        prayerName = if (row.optBoolean("standalone")) "Test alarm" else row.getString("prayer_name")
        val stage = FrameLayout(this).apply { setPadding(dp(28), dp(48), dp(28), dp(40)) }
        alarmPane = buildAlarmPane()
        delayPane = buildDelayPane().apply { visibility = View.GONE }
        delayedPane = buildDelayedPane().apply { visibility = View.GONE }
        for (pane in listOf(alarmPane, delayPane, delayedPane)) {
            stage.addView(pane, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER))
        }
        setContentView(ScrollView(this).apply {
            setBackgroundColor(backdrop); isFillViewport = true
            addView(stage, ViewGroup.LayoutParams(-1, -1))
        })
        if (intent.getBooleanExtra("chooseReminder", false)) openDelay(animate = false)
    }

    private fun buildAlarmPane() = column().apply {
        if (this@PrayerAlarmActivity.id == AlarmRuntime.TEST_ID) addView(text("Test alarm", 14f, gold, mediumFont), wrap(bottom = 8))
        addView(text("It's time to pray", 17f, gold, mediumFont), wrap())
        addView(text(prayerName, 64f, cream, serifFont).apply {
            if (Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
        }, wrap(top = 2, bottom = 36))

        prayText = text("I'm praying", 17f, onPill, mediumFont)
        prayMark = StatusMark(this@PrayerAlarmActivity, onPill).apply { visibility = View.GONE }
        val pill = LinearLayout(this@PrayerAlarmActivity).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER
            background = pill(sage); minimumHeight = dp(60); setPadding(dp(28), 0, dp(28), 0)
            addView(prayText)
            addView(prayMark, LinearLayout.LayoutParams(dp(18), dp(18)).apply { marginStart = dp(10) })
        }
        prayRing = FrameLayout(this@PrayerAlarmActivity).apply {
            setPadding(dp(4), dp(4), dp(4), dp(4))
            background = GradientDrawable().apply {
                cornerRadius = dp(40).toFloat(); setStroke(dp(2), sage); alpha = 0
            }
            isClickable = true
            setOnClickListener { if (!responding) logPrayer() }
            addView(pill, FrameLayout.LayoutParams(-1, dp(60)))
        }
        addView(prayRing, LinearLayout.LayoutParams(-1, -2).apply { gravity = Gravity.CENTER_HORIZONTAL })

        delayButton = pillButton("Delay", tan, onPill) { if (!responding) openDelay(animate = true) }
        loggedCaption = text("", 15f, secondary, regularFont).apply {
            visibility = View.INVISIBLE
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        addView(FrameLayout(this@PrayerAlarmActivity).apply {
            addView(delayButton, FrameLayout.LayoutParams(-1, dp(60)).apply { setMargins(dp(4), dp(8), dp(4), 0) })
            addView(loggedCaption, FrameLayout.LayoutParams(-1, -2).apply { topMargin = dp(16) })
        }, LinearLayout.LayoutParams(-1, -2))
    }

    private fun buildDelayPane() = column().apply {
        addView(text("Delay alarm", 32f, cream, serifFont).apply {
            if (Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
        }, wrap())
        addView(text("Choose how many minutes to wait before your next reminder.", 15f, secondary, regularFont),
            wrap(top = 8))
        addView(text("MINUTES", 12f, gold, mediumFont).apply { letterSpacing = .16f }, wrap(top = 24))
        picker = NumberPicker(ContextThemeWrapper(this@PrayerAlarmActivity, R.style.PrayerDelayDialog)).apply {
            minValue = 1; maxValue = 120
            displayedValues = Array(120) { "${it + 1} min" }
            value = defaultMinutes()
            wrapSelectorWheel = false
            descendantFocusability = NumberPicker.FOCUS_BLOCK_DESCENDANTS
            contentDescription = "Delay minutes"
            if (Build.VERSION.SDK_INT >= 29) {
                textColor = cream
                textSize = 18 * resources.displayMetrics.scaledDensity
                selectionDividerHeight = 0
            }
            setOnValueChangedListener { _, _, _ -> showRingTime() }
        }
        addView(FrameLayout(this@PrayerAlarmActivity).apply {
            addView(View(this@PrayerAlarmActivity).apply { background = rounded(raised, 14) },
                FrameLayout.LayoutParams(-1, dp(44), Gravity.CENTER))
            addView(picker, FrameLayout.LayoutParams(-1, -1))
        }, LinearLayout.LayoutParams(-1, dp(156)).apply { topMargin = dp(4) })
        ringsAgain = text("", 14f, secondary, regularFont)
        addView(ringsAgain, wrap(top = 8))
        delayError = text("", 14f, errorColor, regularFont).apply {
            visibility = View.GONE
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        addView(delayError, wrap(top = 8))
        addView(LinearLayout(this@PrayerAlarmActivity).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(pillButton("Cancel", raised, cream) { if (!responding) closeDelay() },
                LinearLayout.LayoutParams(0, dp(56), 1f).apply { marginEnd = dp(6) })
            addView(pillButton("Delay alarm", tan, onPill) { confirmDelay() },
                LinearLayout.LayoutParams(0, dp(56), 1f).apply { marginStart = dp(6) })
        }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(24) })
        showRingTime()
    }

    private fun buildDelayedPane() = column().apply {
        clock = ClockMark(this@PrayerAlarmActivity, gold)
        addView(clock, LinearLayout.LayoutParams(dp(48), dp(48)))
        delayedTitle = text("", 30f, cream, serifFont).apply {
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        addView(delayedTitle, wrap(top = 18))
        delayedCaption = text("", 15f, secondary, regularFont)
        addView(delayedCaption, wrap(top = 6))
    }

    /** Ten minutes, or less when the prayer's window closes sooner. */
    private fun defaultMinutes(): Int {
        val end = PrayerAlarmPreferences.end(row) ?: return 10
        val left = ((end - System.currentTimeMillis() - 1) / 60_000L).toInt()
        return left.coerceIn(1, 10)
    }

    private fun showRingTime() {
        val at = System.currentTimeMillis() + picker.value * 60_000L
        ringsAgain.text = "$prayerName rings again at ${clockTime(at)}"
    }

    private fun openDelay(animate: Boolean) {
        delayError.visibility = View.GONE
        picker.value = defaultMinutes(); showRingTime()
        if (animate) crossfade(alarmPane, delayPane)
        else { alarmPane.visibility = View.GONE; delayPane.visibility = View.VISIBLE }
    }

    private fun closeDelay() = crossfade(delayPane, alarmPane)

    private fun confirmDelay() {
        if (responding || AlarmAudioService.currentId != id) return
        picker.clearFocus()
        val minutes = picker.value
        val chosen = ReminderChoices.afterMinutes(System.currentTimeMillis(), minutes)
        val end = PrayerAlarmPreferences.end(row)
        val problem = when {
            chosen == null -> "Choose a delay from 1 to 120 minutes."
            end != null && chosen >= end -> "Choose fewer minutes so the reminder is before this prayer's window ends."
            else -> null
        }
        if (problem != null) { delayError.text = problem; delayError.visibility = View.VISIBLE; return }
        outcome = Outcome.Delayed(minutes, chosen!!)
        respond(chosen)
        delayedTitle.text = if (minutes == 1) "Delayed 1 minute" else "Delayed $minutes minutes"
        delayedCaption.text = "$prayerName rings again at ${clockTime(chosen)}."
        crossfade(delayPane, delayedPane)
        clock.sweep()
    }

    private fun logPrayer() {
        if (AlarmAudioService.currentId != id) return
        outcome = Outcome.Logged
        respond(null)
        // Shrink the button to fit "Logging" and a spinner while the response saves.
        val from = prayRing.width
        prayText.animate().cancel()
        prayText.animate().alpha(0f).setDuration(110).withEndAction {
            prayText.text = "Logging"
            prayText.animate().alpha(1f).setDuration(160).start()
        }.start()
        prayMark.visibility = View.VISIBLE; prayMark.spin()
        resizeRing(from, wrapWidth("Logging"), 420)
        delayButton.isClickable = false
        delayButton.animate().alpha(0f).scaleX(.86f).scaleY(.86f).setDuration(260).setInterpolator(ease)
            .withEndAction { delayButton.visibility = View.INVISIBLE }.start()
    }

    private fun accept() {
        if (accepted) return
        accepted = true
        when (outcome) {
            Outcome.Logged -> {
                // Let the spinner turn at least once so the change reads as an answer.
                val wait = (respondedAt + 1100 - SystemClock.uptimeMillis()).coerceAtLeast(0)
                handler.postDelayed({ showLogged() }, wait)
                handler.postDelayed({ finish() }, wait + 3000)
            }
            is Outcome.Delayed -> handler.postDelayed({ finish() }, 2500)
            null -> finish()
        }
    }

    private fun showLogged() {
        prayText.animate().alpha(0f).setDuration(120).withEndAction {
            prayText.text = "Logged"
            prayText.animate().alpha(1f).setDuration(180).start()
        }.start()
        prayMark.check()
        resizeRing(prayRing.width, wrapWidth("Logged"), 300)
        ValueAnimator.ofInt(0, 140).apply {
            duration = 320; interpolator = ease
            addUpdateListener { (prayRing.background as GradientDrawable).alpha = it.animatedValue as Int }
            start()
        }
        loggedCaption.text = "$prayerName logged at ${clockTime(System.currentTimeMillis())}."
        loggedCaption.alpha = 0f; loggedCaption.translationY = dp(6).toFloat(); loggedCaption.visibility = View.VISIBLE
        loggedCaption.animate().alpha(1f).translationY(0f).setStartDelay(220).setDuration(320).setInterpolator(ease).start()
    }

    private fun failed(message: String) {
        val was = outcome
        responding = false; outcome = null; accepted = false
        handler.removeCallbacksAndMessages(null)
        when (was) {
            is Outcome.Delayed -> {
                delayError.text = message; delayError.visibility = View.VISIBLE
                crossfade(delayedPane, delayPane)
            }
            Outcome.Logged -> {
                ringAnimator?.cancel()
                prayText.animate().cancel(); prayText.alpha = 1f
                prayMark.stop(); prayMark.visibility = View.GONE
                prayText.text = "I'm praying"
                (prayRing.layoutParams as LinearLayout.LayoutParams).width = -1; prayRing.requestLayout()
                (prayRing.background as GradientDrawable).alpha = 0
                delayButton.animate().cancel()
                delayButton.visibility = View.VISIBLE; delayButton.isClickable = true
                delayButton.alpha = 1f; delayButton.scaleX = 1f; delayButton.scaleY = 1f
                loggedCaption.visibility = View.INVISIBLE
            }
            null -> {}
        }
        Toast.makeText(this, message, Toast.LENGTH_LONG).show()
    }

    private fun respond(remindAt: Long?) {
        responding = true
        respondedAt = SystemClock.uptimeMillis()
        val response = Intent(this, AlarmAudioService::class.java).setAction("respond")
            .putExtra("id", id).putExtra("confirm", remindAt == null)
            .putExtra("testSession", testSession)
        if (remindAt != null) response.putExtra("remindAt", remindAt)
        startService(response)
        // Stay visible and keep ringing until the native layer accepts and saves it.
    }

    private fun wrapWidth(label: String): Int {
        val textWidth = prayText.paint.measureText(label).toInt()
        return textWidth + dp(10 + 18 + 28 * 2 + 4 * 2)
    }

    private fun resizeRing(from: Int, to: Int, duration: Long) {
        if (from <= 0) return
        ringAnimator?.cancel()
        ringAnimator = ValueAnimator.ofInt(from, to).apply {
            this.duration = duration; interpolator = ease
            addUpdateListener {
                prayRing.layoutParams = prayRing.layoutParams.apply { width = it.animatedValue as Int }
            }
            start()
        }
    }

    private fun crossfade(from: View, to: View) {
        from.animate().cancel(); to.animate().cancel()
        to.alpha = 0f; to.translationY = dp(10).toFloat(); to.visibility = View.VISIBLE
        to.animate().alpha(1f).translationY(0f).setStartDelay(60).setDuration(320).setInterpolator(ease).start()
        from.animate().alpha(0f).setStartDelay(0).setDuration(200).setInterpolator(ease).withEndAction {
            from.visibility = View.GONE; from.alpha = 1f
        }.start()
    }

    private fun clockTime(at: Long) = DateFormat.getTimeFormat(this).format(Date(at))

    private fun column() = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL
    }

    private fun text(value: String, size: Float, color: Int, font: Typeface) = TextView(this).apply {
        text = value; textSize = size; setTextColor(color); typeface = font; gravity = Gravity.CENTER
    }

    private fun pillButton(label: String, fill: Int, ink: Int, action: () -> Unit) =
        text(label, 17f, ink, mediumFont).apply {
            background = pill(fill); isClickable = true; isFocusable = true
            setOnClickListener { action() }
        }

    private fun wrap(top: Int = 0, bottom: Int = 0) =
        LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(top); bottomMargin = dp(bottom) }

    private fun pill(color: Int) = rounded(color, 40)
    private fun rounded(color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color); cornerRadius = dp(radius).toFloat()
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    /** A turning arc while the response saves, then a tick drawn in. */
    private class StatusMark(context: Context, color: Int) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color; style = Paint.Style.STROKE
            strokeWidth = 2 * context.resources.displayMetrics.density
            strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND
        }
        private val box = RectF()
        private val tick = Path()
        private val partial = Path()
        private var angle = 0f
        private var drawn = -1f
        private var animator: ValueAnimator? = null

        fun spin() {
            stop(); drawn = -1f
            animator = ValueAnimator.ofFloat(0f, 360f).apply {
                duration = 800; repeatCount = ValueAnimator.INFINITE; interpolator = LinearInterpolator()
                addUpdateListener { angle = it.animatedValue as Float; invalidate() }
                start()
            }
        }

        fun check() {
            stop()
            animator = ValueAnimator.ofFloat(0f, 1f).apply {
                duration = 340; interpolator = DecelerateInterpolator()
                addUpdateListener { drawn = it.animatedValue as Float; invalidate() }
                start()
            }
        }

        fun stop() { animator?.cancel(); animator = null }

        override fun onDetachedFromWindow() { stop(); super.onDetachedFromWindow() }

        override fun onDraw(canvas: Canvas) {
            val inset = paint.strokeWidth
            box.set(inset, inset, width - inset, height - inset)
            if (drawn < 0) { canvas.drawArc(box, angle, 280f, false, paint); return }
            tick.reset()
            tick.moveTo(width * .18f, height * .54f)
            tick.lineTo(width * .42f, height * .76f)
            tick.lineTo(width * .84f, height * .28f)
            val measure = PathMeasure(tick, false)
            partial.reset()
            measure.getSegment(0f, measure.length * drawn, partial, true)
            canvas.drawPath(partial, paint)
        }
    }

    /** A clock face whose hands sweep forward once when the delay is set. */
    private class ClockMark(context: Context, color: Int) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color; style = Paint.Style.STROKE
            strokeWidth = 2.2f * context.resources.displayMetrics.density
            strokeCap = Paint.Cap.ROUND
        }
        private var turn = 0f
        private var animator: ValueAnimator? = null

        fun sweep() {
            animator?.cancel()
            animator = ValueAnimator.ofFloat(0f, 1f).apply {
                duration = 900; startDelay = 120; interpolator = PathInterpolator(.2f, 0f, 0f, 1f)
                addUpdateListener { turn = it.animatedValue as Float; invalidate() }
                start()
            }
        }

        override fun onDetachedFromWindow() { animator?.cancel(); super.onDetachedFromWindow() }

        override fun onDraw(canvas: Canvas) {
            val cx = width / 2f; val cy = height / 2f
            val r = minOf(cx, cy) - paint.strokeWidth
            canvas.drawCircle(cx, cy, r, paint)
            // The minute hand turns a full circle back to twelve; the hour hand creeps forward.
            hand(canvas, cx, cy, r * .62f, 360f * turn)
            hand(canvas, cx, cy, r * .42f, 95f + 30f * turn)
        }

        private fun hand(canvas: Canvas, cx: Float, cy: Float, length: Float, degrees: Float) {
            val radians = Math.toRadians(degrees.toDouble() - 90)
            canvas.drawLine(cx, cy, cx + length * Math.cos(radians).toFloat(), cy + length * Math.sin(radians).toFloat(), paint)
        }
    }
}
