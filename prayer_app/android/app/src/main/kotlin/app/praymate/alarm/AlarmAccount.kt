package app.praymate.alarm

import android.content.Context

/** Prayer alarms ring only while someone is signed in. */
object AlarmAccount {
    private const val ACCOUNT = "prayer_alarm_account"
    private const val SIGNED_IN = "signed_in"

    // The account ID stays in credential storage. Direct Boot only needs to
    // know whether anyone is signed in, so that flag alone is device-protected.
    private fun session(context: Context) =
        AlarmStore.storage(context).getSharedPreferences("prayer_alarm_session", Context.MODE_PRIVATE)

    /** The signed-in account ID, or null. Readable only once the device is unlocked. */
    fun user(context: Context): String? =
        context.getSharedPreferences(ACCOUNT, Context.MODE_PRIVATE).getString("user", null)

    fun signedIn(context: Context): Boolean {
        val session = session(context)
        if (session.contains(SIGNED_IN)) return session.getBoolean(SIGNED_IN, false)
        // Installs from before this flag rang without it. Keep that until the
        // account file can be read, then record the answer.
        if (!AlarmStore.unlocked(context)) return true
        val signedIn = user(context) != null
        session.edit().putBoolean(SIGNED_IN, signedIn).commit()
        return signedIn
    }

    /** Saves the account and reports whether signing in or out changed. */
    fun sync(context: Context, user: String?): Boolean {
        val changed = signedIn(context) != (user != null)
        context.getSharedPreferences(ACCOUNT, Context.MODE_PRIVATE).edit().putString("user", user).commit()
        session(context).edit().putBoolean(SIGNED_IN, user != null).commit()
        return changed
    }
}
