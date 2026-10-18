# Prayer schedule device check

Use an Android device to verify the local scheduling flow before merging.

1. Open the prayer home screen and allow location access. Confirm that all five
   prayer times appear.
2. In Settings, confirm the location timezone and choose the calculation method
   and Asr calculation used by your local prayer timetable.
3. Close and reopen the app. Confirm that the location and calculation choices
   remain saved.
4. Disable location services and reopen the app. Confirm that saved prayer times
   remain available and the app explains how to restore location access.
5. Restore location services and select **Use current location** in Settings.
   Confirm that the location warning clears and the home screen refreshes.
6. Reopen the app after midnight in the prayer location's timezone. Confirm that
   the home screen shows the new day's schedule.

This check covers schedule calculation and storage. Android alarm delivery is a
separate implementation phase.
