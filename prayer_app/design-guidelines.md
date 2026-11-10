# Prayer UI design system

## Direction

A quiet, dark interface built around daily prayer. Midnight surfaces, warm gold details, sage highlights, and the existing Kaaba illustrations give every screen a shared identity. The next prayer is the home screen's focal point. Other information follows in reading order.

The UI/UX Pro Max skill informed the layout, accessibility, and Flutter implementation. Its general wellness palette and marketing-page suggestions were not a fit for this app. The palette below is the product-specific decision.

## Color tokens

| Token | Value | Use |
| --- | --- | --- |
| Background | `#101824` | App canvas |
| Surface | `#1A2534` | Cards and fields |
| Raised | `#223142` | Icon containers and disabled controls |
| Gold | `#E6BF79` | Primary actions and small accents |
| Green | `#A4D9BC` | Next prayer and confirmed outcomes |
| Text | `#F6F3EC` | Headings and main content |
| Secondary | `#B2BECD` | Supporting text |
| Border | `#344354` | Decorative card separators |
| Outline | `#748499` | Form and button boundaries |
| Error | `#F0A49B` | Error feedback |

Use the tokens in `lib/theme/prayer_theme.dart`. This app has one dark appearance. Do not add per-screen color schemes.

## Type and spacing

Outfit, bundled in `assets/fonts/`, sets the interface. Fraunces (soft, semi-bold) is reserved for page titles and section headings, through `headline*` text styles or `PrayerFonts.heading`. Use the theme's scale rather than ad hoc sizes: display 50 (the next prayer on Home), headline 30 (page titles), section headings 20, title 18, body 15, label 13, overline 11 with 1.3 letter spacing. Prayer times use tabular figures (`PrayerFonts.tabular`). Respect system text scaling, including 3.2x.

Use a 4/8 spacing rhythm, 24-pixel page gutters, and 16 to 24 pixels inside cards. Auth forms stop at 480 pixels wide; main content stops at 720. Cards use 18 to 28 pixel corners. Buttons and standalone controls have at least a 48-pixel touch target.

## Screens

- Today opens with full-width Kaaba artwork, the next prayer, AM/PM, time remaining, a sun/moon path, and the Hijri date over the artwork. The recorded prayer progress and all five schedule rows follow below. The full progress card opens history. Editable prayer rows appear only when an edit handler exists.
- History shows dates beside five prayer columns, explicit empty and error states, a response legend, and missed-prayer counts. Scrolling upward and the Load earlier days button both support pagination. Response buckets describe reminder counts, not elapsed minutes.
- Settings groups calculation, device settings, permissions, app information, and account controls. Device settings open only after the user chooses them.
- Onboarding uses three artwork scenes, page indicators, and a manual Next action. Account screens reuse an arch-shaped artwork frame, labeled fields, and shared buttons.
- Alarms lists each namaz with its next dated ring time and on/off switch. Its editor keeps prayer time separate from the alarm offset and previews sunrise for Fajr. A dated list below the controls shows the native queued alarms. Sound previews use Android's alarm tones and stop when the picker closes.
- The persistent navigation shows Today, History, Alarms, and Settings with a visible selected state and screen-reader selection semantics.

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
