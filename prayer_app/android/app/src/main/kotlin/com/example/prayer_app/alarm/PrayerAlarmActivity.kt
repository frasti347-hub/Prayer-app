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
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import android.widget.Toast
import android.view.Gravity
import android.view.ContextThemeWrapper
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.TextClock
import android.widget.NumberPicker
import org.json.JSONObject
import com.example.prayer_app.R

class PrayerAlarmActivity : Activity() {
    private var id = 0L
    private var testSession: String? = null
    private var responding = false
    private var reminderDialog: AlertDialog? = null
    private var reminderError: TextView? = null
    private var keepAlarmOpen: OnBackInvokedCallback? = null
    private val backgroundColor = Color.rgb(16, 24, 36)
    private val textColor = Color.rgb(246, 243, 236)
    private val gold = Color.rgb(230, 191, 121)
    private val changed = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.getLongExtra("responseId", 0) == id && intent.hasExtra("responseError")) {
                responding = false
                val message = intent.getStringExtra("responseError") ?: "Could not save your response. Try again."
                reminderError?.text = message
                Toast.makeText(this@PrayerAlarmActivity, message, Toast.LENGTH_LONG).show()
            }
            if (AlarmAudioService.currentId != id) finish()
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
        window.statusBarColor = backgroundColor; window.navigationBarColor = backgroundColor
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(changed, IntentFilter(AlarmRuntime.CHANGED), RECEIVER_NOT_EXPORTED)
        else registerReceiver(changed, IntentFilter(AlarmRuntime.CHANGED))
        showAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); setIntent(intent); showAlarm(intent) }
    override fun onResume() { super.onResume(); if (AlarmAudioService.currentId != id) finish() }
    @Deprecated("The ringing alarm is completed or delayed, never dismissed with Back")
    override fun onBackPressed() { }
    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= 33) keepAlarmOpen?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
        reminderDialog?.dismiss(); unregisterReceiver(changed); super.onDestroy()
    }

    private fun showAlarm(intent: Intent) {
        reminderDialog?.dismiss()
        id = intent.getLongExtra("id", 0)
        responding = false
        val row = if (id == AlarmRuntime.TEST_ID) AlarmRuntime.test(this) else AlarmStore.change(this) { rows ->
            rows.firstOrNull { it.getLong("id") == id && it.getString("status") == "firing" }
        }
        if (row == null) { finish(); return }
        testSession = if (id == AlarmRuntime.TEST_ID) row.optString("session") else null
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
        label(if (row.optBoolean("standalone")) "Test alarm" else "Time for ${row.getString("prayer_name")}", 40f, textColor, 20)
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
        button("Delay", false) { chooseReminder(row) }
        scroll.addView(content); setContentView(scroll)
        if (intent.getBooleanExtra("chooseReminder", false)) chooseReminder(row)
    }

    private fun chooseReminder(row: JSONObject) {
        if (reminderDialog?.isShowing == true) return
        val expectedId = id
        val dialogContext = ContextThemeWrapper(this, R.style.PrayerDelayDialog)
        val surface = Color.rgb(26, 37, 52)
        val raised = Color.rgb(34, 49, 66)
        val secondary = Color.rgb(178, 190, 205)
        val border = Color.rgb(52, 67, 84)
        fun panel(color: Int, radius: Int, stroke: Int? = null) = GradientDrawable().apply {
            setColor(color)
            cornerRadius = dp(radius).toFloat()
            stroke?.let { setStroke(dp(1), it) }
        }
        fun label(text: String, size: Float, color: Int) = TextView(dialogContext).apply {
            this.text = text; textSize = size; setTextColor(color)
        }
        val picker = NumberPicker(dialogContext).apply {
            minValue = 0
            maxValue = 120
            displayedValues = Array(121) { minutes ->
                when (minutes) { 0 -> "Choose minutes"; 1 -> "1 minute"; else -> "$minutes minutes" }
            }
            value = 0
            wrapSelectorWheel = false
            descendantFocusability = NumberPicker.FOCUS_BLOCK_DESCENDANTS
            contentDescription = "Delay minutes"
            if (Build.VERSION.SDK_INT >= 29) {
                textColor = this@PrayerAlarmActivity.textColor
                textSize = 24 * resources.displayMetrics.scaledDensity
                selectionDividerHeight = dp(1)
            }
        }
        val error = label("", 14f, Color.rgb(240, 164, 155)).apply {
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        reminderError = error
        val content = LinearLayout(dialogContext).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(24), dp(24), dp(8))
            addView(label("Delay alarm", 21f, textColor).apply {
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                if (Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
            })
            addView(label("Choose how many minutes to wait before your next reminder.", 14f, secondary),
                LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8); bottomMargin = dp(20) })
            addView(LinearLayout(dialogContext).apply {
                orientation = LinearLayout.VERTICAL
                background = panel(raised, 20, border)
                setPadding(dp(16), dp(16), dp(16), dp(12))
                addView(label("MINUTES", 12f, gold).apply {
                    gravity = Gravity.CENTER; letterSpacing = .12f
                    typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                })
                addView(picker, LinearLayout.LayoutParams(-1, dp(180)))
                addView(label("Scroll to choose · 1–120 min", 12f, secondary).apply { gravity = Gravity.CENTER })
            }, LinearLayout.LayoutParams(-1, -2))
            addView(error, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(12) })
        }
        val dialog = AlertDialog.Builder(dialogContext)
            .setView(ScrollView(dialogContext).apply { addView(content) })
            .setPositiveButton("Delay alarm", null)
            .setNegativeButton("Back", null)
            .setCancelable(false)
            .create()
        reminderDialog = dialog
        dialog.setCanceledOnTouchOutside(false)
        dialog.setOnDismissListener {
            if (reminderDialog === dialog) { reminderDialog = null; reminderError = null }
        }
        dialog.setOnShowListener {
            dialog.window?.setBackgroundDrawable(panel(surface, 24, border))
            for (which in listOf(DialogInterface.BUTTON_NEGATIVE, DialogInterface.BUTTON_POSITIVE)) {
                dialog.getButton(which).apply {
                    val filled = which == DialogInterface.BUTTON_POSITIVE
                    isAllCaps = false; textSize = 15f
                    typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                    setTextColor(if (filled) backgroundColor else textColor)
                    backgroundTintList = null
                    background = panel(if (filled) gold else surface, 16, if (filled) gold else border)
                    minHeight = dp(56)
                    setPadding(dp(20), dp(12), dp(20), dp(12))
                    (layoutParams as? LinearLayout.LayoutParams)?.let {
                        it.marginStart = dp(6); it.marginEnd = dp(6)
                        it.topMargin = dp(8); it.bottomMargin = dp(16)
                        layoutParams = it
                    }
                }
            }
            dialog.getButton(DialogInterface.BUTTON_NEGATIVE).setOnClickListener {
                // Return to the ringing screen without responding or stopping playback.
                if (!responding) dialog.dismiss()
            }
            dialog.getButton(DialogInterface.BUTTON_POSITIVE).setOnClickListener {
                if (responding || AlarmAudioService.currentId != expectedId) return@setOnClickListener
                picker.clearFocus()
                val chosen = ReminderChoices.afterMinutes(System.currentTimeMillis(), picker.value)
                val end = PrayerAlarmPreferences.end(row)
                when {
                    chosen == null -> error.text = "Choose a delay from 1 to 120 minutes."
                    end != null && chosen >= end -> error.text = "Choose fewer minutes so the reminder is before this prayer's window ends."
                    else -> respond(chosen)
                }
            }
        }
        dialog.show()
    }

    private fun respond(remindAt: Long?) {
        responding = true
        val response = Intent(this, AlarmAudioService::class.java).setAction("respond")
            .putExtra("id", id).putExtra("confirm", remindAt == null)
            .putExtra("testSession", testSession)
        if (remindAt != null) response.putExtra("remindAt", remindAt)
        startService(response)
        // Stay visible and keep ringing until the native layer accepts and saves it.
    }
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
