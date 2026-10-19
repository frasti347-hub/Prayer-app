package com.example.prayer_app.alarm

import android.app.Activity
import android.app.AlertDialog
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.DialogInterface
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
import android.widget.TimePicker
import java.util.Calendar
import org.json.JSONObject

class PrayerAlarmActivity : Activity() {
    private var id = 0L
    private var responding = false
    private var reminderDialog: AlertDialog? = null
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
    override fun onDestroy() { reminderDialog?.dismiss(); unregisterReceiver(changed); super.onDestroy() }

    private fun showAlarm(intent: Intent) {
        reminderDialog?.dismiss()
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
        button("I'm praying", true) { respond(null) }
        button("Choose when I'll pray", false) { chooseReminder(row) }
        if (id == AlarmRuntime.TEST_ID) button("Stop test alarm", false) { AlarmRuntime.cancelTest(this); finish() }
        scroll.addView(content); setContentView(scroll)
        if (intent.getBooleanExtra("chooseReminder", false)) chooseReminder(row)
    }

    private fun chooseReminder(row: JSONObject) {
        if (reminderDialog?.isShowing == true) return
        val expectedId = id
        val clock = Calendar.getInstance()
        val picker = TimePicker(this).apply {
            setIs24HourView(true)
            hour = clock.get(Calendar.HOUR_OF_DAY)
            minute = clock.get(Calendar.MINUTE)
        }
        var explicitlyChosen = false
        picker.setOnTimeChangedListener { _, _, _ -> explicitlyChosen = true }
        val error = TextView(this).apply { setTextColor(Color.rgb(245, 156, 156)); textSize = 16f }
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), 0, dp(16), dp(8))
            addView(picker)
            addView(error)
        }
        val dialog = AlertDialog.Builder(this, android.R.style.Theme_Material_Dialog_Alert)
            .setTitle("When will you pray?")
            .setView(ScrollView(this).apply { addView(content) })
            .setPositiveButton("Remind me then", null)
            .setNegativeButton("Cancel", null)
            .create()
        reminderDialog = dialog
        dialog.setOnDismissListener { if (reminderDialog === dialog) reminderDialog = null }
        dialog.setOnShowListener {
            dialog.getButton(DialogInterface.BUTTON_POSITIVE).setOnClickListener {
                if (responding || AlarmAudioService.currentId != expectedId) return@setOnClickListener
                picker.clearFocus()
                val chosen = ReminderChoices.at(System.currentTimeMillis(), picker.hour, picker.minute)
                val end = PrayerAlarmPreferences.end(row)
                when {
                    !explicitlyChosen -> error.text = "Choose when you will pray."
                    chosen == null -> error.text = "Choose a future time within the next 2 hours."
                    end != null && chosen >= end -> error.text = "Choose a time before this prayer's window ends."
                    else -> { dialog.dismiss(); respond(chosen) }
                }
            }
        }
        dialog.show()
    }

    private fun respond(remindAt: Long?) {
        responding = true
        val response = Intent(this, AlarmAudioService::class.java).setAction("respond")
            .putExtra("id", id).putExtra("confirm", remindAt == null)
        if (remindAt != null) response.putExtra("remindAt", remindAt)
        startService(response)
        finish()
    }
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
