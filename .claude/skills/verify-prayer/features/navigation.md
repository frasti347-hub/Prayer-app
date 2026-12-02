# Tab navigation

The bottom bar switches between Today, History, Alarms, and Settings with one crossfade, while the Kaaba artwork resizes between pages as one picture.

## Sub-features

- NA1 opens each tab from Today and between tabs with one transition, keeping Today at the bottom with at most one tab over it.
- NA2 follows the switch timeline: the artwork resizes over 420 ms, the old page fades over 140 ms, the new one fades in from 110 to 370 ms, and the tab highlight slides over 320 ms. Reduced motion keeps only the fades.
- NA3 switches cleanly from a scrolled page: its artwork fades with its text instead of showing a second Kaaba, and Today returns at the top after another tab covered it.

## How to get to it (user POV)

Tap `Today`, `History`, `Alarms`, or `Settings` in the bottom bar. Their accessibility labels are `Home`, `Prayer grid`, `Alarms`, and `Settings`. Today is reached only after sign-in and startup setup.

## Driving it with Flutter and the emulator

Preconditions: resolved Flutter packages. The device path needs a signed-in account, because Today and the bottom bar only show after sign-in, and the runner's disposable user is signed out.

- Run `flutter test --no-pub test/tab_navigation_test.dart`. It samples every switch kind against the timeline, checks that both artworks share one rectangle mid-switch, that switching between two tabs never uncovers Today, and that a scrolled Today fades its artwork and returns at the top for History and Alarms.
- On a signed-in emulator, record the screen with `adb -s <serial> shell screenrecord`, swipe Today up, tap `History`, tap `Today`, then repeat with `Alarms`. Extract frames around each tap with `ffmpeg`. Require one Kaaba in every frame of the switch away from a scrolled Today, and Today's date and `Fajr` header fully visible when it returns. In Git Bash, set `MSYS_NO_PATHCONV=1` so `/sdcard` paths reach the device unchanged.

## Gotchas

- The code lives in `lib/navigation/prayer_tab_route.dart`, `lib/navigation/tab_motion.dart`, `lib/state/page_artwork.dart`, and `lib/widgets/artwork_page.dart`.
- Single screenshots miss the switch; it lasts 490 ms. Use a recording.
- The device runner returns to the app with `am start`, not a tab tap, so it does not cover tab switching.
