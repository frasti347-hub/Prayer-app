package com.example.prayer_app.alarm

import android.app.Activity
import android.app.AlertDialog
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.TextClock

class PrayerAlarmActivity : Activity() {
    private var id = 0L
    private var responding = false
    private val backgroundColor = Color.rgb(16, 24, 36)
    private val textColor = Color.rgb(246, 243, 236)
    private val gold = Color.rgb(230, 191, 121)
    private val changed = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (AlarmAudioService.currentId != id) finish()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(true); setTurnScreenOn(true) }
        else window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = backgroundColor; window.navigationBarColor = backgroundColor
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(changed, IntentFilter(AlarmRuntime.CHANGED), RECEIVER_NOT_EXPORTED)
        else registerReceiver(changed, IntentFilter(AlarmRuntime.CHANGED))
        showAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); setIntent(intent); showAlarm(intent) }
    override fun onResume() { super.onResume(); if (AlarmAudioService.currentId != id) finish() }
    override fun onDestroy() { unregisterReceiver(changed); super.onDestroy() }

    private fun showAlarm(intent: Intent) {
        id = intent.getLongExtra("id", 0)
        responding = false
        val row = if (id == AlarmRuntime.TEST_ID) AlarmRuntime.test(this) else AlarmStore.change(this) { rows ->
            rows.firstOrNull { it.getLong("id") == id && it.getString("status") == "firing" }
        }
        if (row == null) { finish(); return }
        val scroll = ScrollView(this).apply { setBackgroundColor(backgroundColor); isFillViewport = true }
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
            setPadding(dp(28), dp(48), dp(28), dp(32))
        }
        fun label(text: String, size: Float, color: Int, gap: Int = 16) {
            content.addView(TextView(this).apply {
                this.text = text; textSize = size; setTextColor(color); gravity = Gravity.CENTER
                importantForAccessibility = android.view.View.IMPORTANT_FOR_ACCESSIBILITY_YES
            }, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(gap) })
        }
        label("PrayerApp", 20f, gold, 52)
        if (id == AlarmRuntime.TEST_ID) label("Test alarm", 16f, gold, 12)
        label("Time for ${row.getString("prayer_name")}", 40f, textColor, 20)
        content.addView(TextClock(this).apply {
            textSize = 24f; setTextColor(textColor); gravity = Gravity.CENTER
        }, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(16) })
        label("Take a moment for your prayer.", 17f, Color.rgb(178, 190, 205), 56)
        fun button(text: String, filled: Boolean, action: () -> Unit) {
            content.addView(Button(this).apply {
                this.text = text; isAllCaps = false; textSize = 18f; minHeight = dp(64)
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                setTextColor(if (filled) backgroundColor else textColor)
                backgroundTintList = ColorStateList.valueOf(if (filled) Color.rgb(164, 217, 188) else Color.rgb(34, 49, 66))
                background = GradientDrawable().apply { cornerRadius = dp(18).toFloat(); setColor(if (filled) Color.rgb(164, 217, 188) else Color.rgb(34, 49, 66)) }
                setPadding(dp(12), dp(16), dp(12), dp(16))
                setOnClickListener { if (!responding) action() }
            }, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(12) })
        }
        val snooze = PrayerAlarmPreferences.get(this, row.getString("prayer_name")).snooze
        button("I'm praying", true) { respond(null) }
        button("Snooze for $snooze minutes", false) { respond(snooze) }
        button("Choose another duration", false) {
            val durations = intArrayOf(5, 10, 15, 20, 30, 40, 60)
            AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
                .setTitle("Remind me in")
                .setItems(durations.map { "$it minutes" }.toTypedArray()) { _, index -> respond(durations[index]) }
                .setNegativeButton("Cancel", null).show()
        }
        if (id == AlarmRuntime.TEST_ID) button("Stop test alarm", false) { AlarmRuntime.cancelTest(this); finish() }
        scroll.addView(content); setContentView(scroll)
    }

    private fun respond(minutes: Int?) {
        responding = true
        startService(Intent(this, AlarmAudioService::class.java).setAction("respond")
            .putExtra("id", id).putExtra("confirm", minutes == null)
            .putExtra("minutes", minutes ?: 10))
        finish()
    }
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
