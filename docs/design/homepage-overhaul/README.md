# Homepage overhaul

The homepage carries the Kaaba scene's ground colour through the prayer list and bottom navigation. `home-day.png`, `home-evening.png`, and `home-night.png` are actual Flutter renders with sample data. The two `other-tabs-*-concept.png` files are generated proposals for History, Alarms, and Settings. Those screens retain their existing appearance in the app.

## Time and colour

`HomeController.artwork` remains the authority for time selection. The homepage selects `HomePalette` from the displayed asset, including artwork preview overrides. The artwork, page, cards, labels, navigation, and system navigation bar therefore share one state.

- Day begins at the calculated Fajr time. The ground is sand with dark text.
- Evening begins at the calculated Asr time. The ground is warm dusk sand with dark text.
- Night begins at the calculated Isha time and continues until Fajr. The ground is blue-grey with light text.
- Without calculated times, the existing fallback boundaries are 06:00, 16:00, and 20:00.

The sun and moon path still follows sunrise and sunset. The Hijri date still rolls over at sunset. Neither rule changes to match the palette boundaries.

The theme is scoped beneath `PostLoginScreen`. Shared widgets retain their previous colours when `HomePalette` is absent. The original onboarding and authentication illustrations remain in use on those screens.

The artwork's broad foreground shading has been reduced, and the brighter ground continues to the image edge. The homepage background matches that ground. One smooth artwork mask blends the lower edge into the page. The date has no separate fade. Image-based regression checks compare each palette with both the open-ground pixels beside the Kaaba and the lower image edge.

Wide layouts place the scene beside the prayer list. At large text sizes, homepage navigation uses two rows so its labels stay readable.

## Verification

From `prayer_app`, the following checks pass:

```powershell
flutter analyze --no-pub
flutter test --no-pub test/home_palette_test.dart test/home_screen_test.dart test/ui_rehaul_layout_test.dart test/tab_navigation_test.dart test/state/home_controller_test.dart tool/render_home_preview.dart
```

The focused run passes 64 checks. Coverage includes ground-colour matching, Fajr, Asr, Isha, and midnight transitions, normal text contrast of at least 4.5:1 on homepage surfaces, palette isolation between tabs, countdown behaviour, touch targets, and reduced motion. Layout checks cover small phones, landscape, tablets, and text scaling up to 3.2. The render tool writes screenshots under `prayer_app/build`.

These checks use Flutter's widget renderer. No physical-device test is claimed.

## Image generation briefs

The built-in ImageGen tool produced the following assets. These briefs record the final visual requirements for future variants.

The active artwork includes the [brighter-ground edits and exact prompts](brighter-ground-prompts.md). Those edits reduce the painted foreground shading while preserving the composition.

**Homepage daytime artwork:** Use the existing faceted Kaaba and palm illustration and the approved homepage mockup as references. Show the complete Kaaba standing on sand, palms at the sides, and low blue-grey mountains. Reserve the upper half for calm blue sky. Keep the lower edge flat sand `#CFB58D` for continuity with the UI. Include no text, controls, sun marker, or orbit because Flutter renders them.

**Homepage evening artwork:** Preserve the daytime composition and object positions. Change only lighting and palette to a muted slate and peach sunset, dusty mountains, and warm sand `#AA8068`. Keep the ground edge simple. Include no UI, sun, or moon.

**Homepage night artwork:** Preserve the daytime composition and object positions. Change only lighting and palette to midnight blue sky with subtle stars, slate mountains, dark sage palms, and blue-grey ground `#24343F`. Retain readable golden bands on the Kaaba. Include no UI or moon.

**Other tabs, daytime proposal:** Use the current History, Alarms, and Settings screenshots as content references. Show three flat portrait screens on one board, with continuous sand backgrounds, lighter sand cards, dark text, and sage selections. Preserve the history grid and semantic colours, next-alarm card and daily alarm controls, calculation fields, and reminder settings. Include the four existing navigation destinations. Use only a small landscape strip at the top.

**Other tabs, night proposal:** Preserve the daytime proposal's layout and content. Change the page ground to `#24343F`, cards to `#30434F`, primary text to `#F6F3EC`, secondary text to `#C0CDD3`, and accents to `#E6BF79`. Preserve the history status colours and dark symbols. Change the landscape strip to night lighting.
