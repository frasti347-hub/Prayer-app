package app.praymate.social

import android.app.Instrumentation
import android.app.UiAutomation
import android.os.SystemClock
import java.io.FileInputStream

/**
 * Binds the real Accessibility service through Android, then checks that
 * turning the blocker off can remove the grant. Restores the previous settings.
 */
object SocialBlockerReleaseCheck {
    fun run(instrumentation: Instrumentation): Int {
        val context = instrumentation.targetContext
        // The default UiAutomation connection unbinds every other Accessibility service.
        val automation = instrumentation.getUiAutomation(UiAutomation.FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES)
        fun shell(command: String): String {
            val output = automation.executeShellCommand(command)
            return FileInputStream(output.fileDescriptor).use { it.readBytes().decodeToString().trim() }
                .also { output.close() }
        }
        fun waitFor(what: String, condition: () -> Boolean) {
            val deadline = SystemClock.uptimeMillis() + 20_000
            while (!condition()) {
                check(SystemClock.uptimeMillis() < deadline) { "Timed out waiting for $what" }
                SystemClock.sleep(200)
            }
        }
        val services = shell("settings get secure enabled_accessibility_services")
        val enabled = shell("settings get secure accessibility_enabled")
        val component = "${context.packageName}/${PrayerAccessibilityService::class.java.name}"
        try {
            shell("settings put secure enabled_accessibility_services $component")
            shell("settings put secure accessibility_enabled 1")
            waitFor("Android to bind the Accessibility service") {
                PrayerAccessibilityService.connected && SocialBlockerConfig.accessibility(context)
            }
            var released = false
            instrumentation.runOnMainSync { released = PrayerAccessibilityService.release() }
            check(released) { "A connected service must be able to switch itself off" }
            waitFor("Android to remove the Accessibility grant") {
                !SocialBlockerConfig.accessibility(context) && !PrayerAccessibilityService.connected
            }
            instrumentation.runOnMainSync { released = PrayerAccessibilityService.release() }
            check(!released) { "A stopped service must report that Settings is needed" }
            return 3
        } finally {
            fun restore(key: String, value: String) =
                shell(if (value == "null") "settings delete secure $key" else "settings put secure $key $value")
            restore("enabled_accessibility_services", services)
            restore("accessibility_enabled", enabled)
        }
    }
}
