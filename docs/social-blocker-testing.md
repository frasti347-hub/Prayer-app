# Social blocker device checks

1. Open Settings, then the Social app blocker row. Enable the main switch and select Instagram, X, or Reddit. Install the selected official app if shown as not installed.
2. Read the disclosure and enable PrayerApp in Android Accessibility and Notification Access using the provided buttons. Return to PrayerApp and confirm access status updates.
3. Set up location/prayer times. While the current prayer is unconfirmed, opening a selected app should show the pending prayer with Go Home and Go to PrayerApp. Home must remain usable; reopening the app must show the cover again.
4. Confirm the current prayer through the existing prayer flow. The cover should disappear; the next prayer starts its own blocking period, including Isha to Fajr overnight.
5. Play supported media from a selected app, including in the background. While blocked, playback should pause. Notification resume attempts should be paused again. Unselected apps and PrayerApp alarm audio must continue normally; unlocking must not resume music automatically.
6. Turn off one app: only that app is exempt. Turn off the main switch: all blocking stops, and the app selections remain saved.
7. Repeat with PrayerApp removed from Recents, after reboot/unlock, and across the next prayer boundary while a selected app remains open. Check permission revocation, missing schedule, offline operation, and phone battery restrictions.

Android only exposes control for supported media sessions. Some social app players ignore pause or expose no session. This cannot guarantee silence for every sound; notifications are deliberately retained. Physical-device checks and actual social app playback are required before release.
