# Home screen widgets

Two Android widgets show the saved prayers without opening the app: `Next prayer` (2x2) and `Today's prayers` (4x2).

## Sub-features

- W1 shows the first saved prayer after now. The background follows the clock, not the prayer shown: dawn from Fajr, day from sunrise, evening from Asr, night from Isha.
- W2 marks today's prayers on the wide widget: a tick when prayed, a cross when missed, an open circle when not recorded, a dot when upcoming. Signed out, or for another account's outcomes, it never shows a result.
- W3 changes by itself at each prayer, sunrise and midnight while the app is closed, and after a reboot, a clock change, an answered prayer, or signing in or out.
- W4 opens Today when tapped, and reuses the open app instead of starting a second copy.
- W5 shows `No prayer times yet` before a location is set and `Times out of date` once every saved time has passed.

## How to get to it (user POV)

Hold an empty part of the home screen, tap `Widgets`, search `Praymate`, open the entry, tap a widget, then `Add`.

## Driving it with instrumentation and the emulator

Preconditions: both debug APKs built and installed on an idle `PrayerVerify_API_36`.

- Run `adb -s <serial> shell am instrument -w -e widgetsOnly true app.praymate.test/app.praymate.alarm.AlarmInstrumentation`. It checks W1, W2 and W5 against fixed prayers, reads an isolated database, and draws both widgets in every sky and several sizes. The full native run includes it.
- Collect the drawings with `adb -s <serial> exec-out run-as app.praymate tar c -C cache widget-pictures` and look at them. The checks prove that drawing works, not that it looks right. `digit-0` to `digit-9` put every digit behind the roof.
- Run `flutter test --no-pub test/auth_flow_test.dart` for W4's return to Today from another tab.
- For W3, place both widgets, save prayers with the next one a few minutes away, press Home, and run `am kill app.praymate`. Confirm `pidof app.praymate` is empty before the prayer and that the widget moves on after it. `dumpsys alarm` lists the wait as `WIDGET_TICK`.

## Gotchas

- `am force-stop` also cancels the widget's alarm, so it cannot stand in for a closed app.
- The runner's journey uses a disposable Android user and does not place widgets. W3 and W4 on a home screen need the steps above.
- `res/drawable-nodpi/widget_preview_*.webp` are the `small-preview` and `wide-preview` drawings. Replace them after changing `PrayerWidgetArt.kt`. The artwork layers come from `tool/build_widget_art.py`.
- The code lives in `android/app/src/main/kotlin/app/praymate/widget/`.
