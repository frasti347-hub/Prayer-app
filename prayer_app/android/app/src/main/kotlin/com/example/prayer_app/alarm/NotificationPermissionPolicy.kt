package com.example.prayer_app.alarm

/** A repeated request must provide a working route even after Android stops prompting. */
object NotificationPermissionPolicy {
    fun shouldRequest(api: Int, granted: Boolean, requestedBefore: Boolean, channelBlocked: Boolean) =
        api >= 33 && !granted && !requestedBefore && !channelBlocked
}
