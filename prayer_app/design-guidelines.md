# Prayer UI design system

## Direction

Every page is built around the Kaaba artwork for the time of day: dawn, day, evening or night. The picture sits at the top and its ground fades into the page, which stays that ground colour down to the tab bar. Delft Blue, Taupe Gray and Earth Yellow sit on top of the ground. The next prayer is the home screen's focal point. Other information follows in reading order.

The UI/UX Pro Max skill informed the layout, accessibility, and Flutter implementation. Its suggested palettes were not a fit for this app. The colours below are the product-specific decision.

## Color tokens

Artwork pages take their colours from `HomePalette` in `lib/theme/home_palette.dart`, one palette per artwork:

| Role | Day | Evening | Dawn | Night |
| --- | --- | --- | --- | --- |
| Page (the artwork's ground) | `#EDC589` | `#DA9766` | `#CFA5A1` | `#375773` |
| Box | `#F5E2BF` | `#E8C09D` | `#E2C5C1` | `#2D4560` |
| Text | `#262A3D` | `#221E29` | `#25222F` | `#F6F1EA` |
| Accent (links, icons, headings) | Delft `#353B56` | `#2B3047` | Delft `#353B56` | `#FCC57F` |
| Buttons and switches | Delft | Delft | Delft | Earth Yellow `#FBB45E` |

- One box per page that should stand out is filled Delft Blue `#353B56`, with cream text and Earth Yellow. Examples are Home's next prayer, the next alarm, the missed-prayer summary, the app blocker and the alarm time. `PagePanel(highlighted: true)` re-themes its contents.
- Boxes have no borders. They are told apart by fill only.
- Prayed green, missed red and the history response colours stay the same on every page.

Sign in, sign up and dialogs use the deep tokens in `PrayerColors` (`lib/theme/prayer_theme.dart`): background `#1C2032`, surface `#2A2F45`, raised `#353B56`, Earth Yellow `#FBB45E` for actions with `#251211` button text, text `#F6F1EA`, secondary `#C4BDCB`, outline `#847C8C`. Account screens add a sunset band at the top that fades from Delft Blue through Taupe and Persian Orange to Earth Yellow.

## Type and spacing

Outfit, bundled in `assets/fonts/`, sets the whole interface, headings included. Fraunces (soft, semi-bold) is used only for the sign-in welcome. Use the theme's scale rather than ad hoc sizes: display 50 (the next prayer on Home), headline 30 (page titles), section headings 18 to 20, title 18, body 15, label 13, overline 11 with 1.3 letter spacing. Prayer and alarm times use tabular figures (`PrayerFonts.tabular`). Respect system text scaling, including 3.2x.

Use a 4/8 spacing rhythm, 24-pixel page gutters, and 16 to 24 pixels inside cards. Auth forms stop at 480 pixels wide; main content stops at 720. Cards use 18 to 28 pixel corners. Buttons and standalone controls have at least a 48-pixel touch target.

## Screens

- Today opens with full-width Kaaba artwork, the next prayer, AM/PM, time remaining, a sun/moon path, and the Hijri date over the artwork. The recorded prayer progress and all five schedule rows follow below. The full progress card opens history. Editable prayer rows appear only when an edit handler exists.
- History shows dates beside five prayer columns, explicit empty and error states, a response legend, and missed-prayer counts. Scrolling upward and the Load earlier days button both support pagination. Response buckets describe reminder counts, not elapsed minutes.
- Settings groups calculation, device settings, permissions, app information, and account controls. Device settings open only after the user chooses them.
- Onboarding uses three artwork scenes, page indicators, and a manual Next action. Account screens reuse an arch-shaped artwork frame, labeled fields, and shared buttons.
- Alarms lists each namaz with its next dated ring time and on/off switch. Its editor keeps prayer time separate from the alarm offset and previews sunrise for Fajr. Sound previews use Android's alarm tones and stop when the picker closes.
- The persistent navigation shows Today, History, Alarms, and Settings with a visible selected state and screen-reader selection semantics.
- Pages other than Home use `ArtworkPage` (`lib/widgets/artwork_page.dart`): a shorter band of the same artwork with the title and actions on the sky, sized so the Kaaba sits below the title. Setup, the alarm editor, the ringtone list and the app blocker use it too.
- Switching tabs takes 420 ms (`PrayerTabRoute`). The new page fades in over the old one. Both draw the artwork at the same height on every frame, so the picture seems to resize in place. The old page's text fades out first, then the new page's text rises 10 pixels into place. The tab bar's highlight slides to the new tab. With reduced motion the switch is instant.

## Home screen widgets

Both Android widgets lead with the next prayer's time in El Messiri, which is used nowhere else, and set the rest in Outfit. The small one shows the prayer's name and time above a centered Kaaba, with nothing overlapping. The wide one tucks the time behind the Kaaba's roof. Its arc has one point above each prayer's column and passes behind the palms and mountains, with a sun (a crescent at night) on the next prayer. The line is bright up to that point and faint after it.

The background follows the current time, not the prayer shown. Widgets have no countdown, AM/PM or buttons. Marks differ in shape as well as color, and the full text is available to screen readers.

## Accessibility and interaction

Keep content scrollable under large text, landscape orientation, safe areas, and an open keyboard. Use native Material interaction feedback and focus handling. Hide decorative imagery and icons from screen readers. Give every icon control a name. Keep labels and status text alongside color indicators.

The sky marker follows real clock updates, with a short transition between positions. It does not loop or run an accelerated day. Reduced motion updates the position immediately. The layouts are verified with reduced motion enabled. Form values, validation, autofill, controller ownership, routing, and persistence remain in their existing layers.

## Day and night header

Sunrise and sunset use the saved coordinates and timezone through the existing Adhan calculation library. The sun crosses the arc between sunrise and sunset. After sunset, a crescent crosses the same arc until the next sunrise. The moon path is a schematic night indicator, not an astronomical moon-position prediction. Before location is available, the sky uses an approximate 06:00/18:00 cycle, which is identified in its screen-reader description. The artwork uses a day/evening/night fallback until calculated prayer boundaries are available.

The Hijri date uses the offline tabular Islamic civil calendar and advances at the calculated local sunset. Its tooltip explains that local crescent-sighting dates may differ. Calendar references are [ICU's Islamic civil calendar](https://github.com/unicode-org/icu/blob/main/icu4c/source/i18n/islamcal.cpp) and the [US Naval Observatory's tabular Islamic calendar notes](https://aa.usno.navy.mil/data/islamic_observances). No network access or new dependency is required. The fixed debug night override is off by default so artwork follows the real clock.

## Verification and previews

Run `flutter analyze` and `flutter test`. The responsive regression suite covers all screens at 375 x 812, 320 x 568 with 2x text, 844 x 390 landscape, 1024 x 768 tablet, and 390 x 844 with 3.2x text and reduced motion.

Run `flutter test --no-pub tool/render_ui_rehaul.dart` to render actual Flutter widgets into `build/ui_rehaul/`. The script uses isolated fixtures and never writes example records into the app database. It captures onboarding, every account screen, home and the schedule, history and its summary, and settings.

Run `flutter test --no-pub tool/render_home_preview.dart` for morning, noon, evening, and night examples of the sky header. Calendar and solar tests verify reference dates, sunset rollover, location timezone handling, day/night progress, animation updates, and reduced motion.

Debug builds continue to replay onboarding as before. Device-level TalkBack, location prompts, and keyboard behavior should be checked on Android before merging.
