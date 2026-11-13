---
name: pick-flutter-library
description: Pick the right Flutter package or shared PrayerApp widget for a UI task, from a curated list. Use before adding any pub.dev dependency, and before hand-building a toast, bottom sheet, dialog, animated number, OTP field, chart, loading skeleton, long list or haptic response in PrayerApp.
---

# Picking the right Flutter library

Adapted from Emil Kowalski's `pick-ui-library` skill (MIT, see LICENSE) for this Flutter project. The method is the same: one firm pick per task, check what is already in the project, and never hand-build what a shared widget or a trusted package already does.

## How to use this

1. Name the task, not the package someone mentioned. "Show a message after saving" is a toast task, even if the request says SnackBar.
2. Look in the project before anything else:
   - `prayer_app/lib/widgets/` for a shared widget that already does the job. Use it and extend it there instead of building a second one inside a screen.
   - `prayer_app/pubspec.yaml` for a package from the list below.
   - `prayer_app/lib/theme/` for colors, fonts and the type scale. Use `PrayerColors`, `PrayerFonts`, `HomePalette` and the `TextTheme` instead of literal colors and font sizes.
3. Recommend one option and say in one sentence what it does. Don't list alternatives when the table below has an answer.
4. Adding a dependency changes the project, so say which package you plan to add and why before running `flutter pub add`. If the project already uses a competing package, mention it, but don't swap it unless asked.
5. If the task isn't in the list, say so plainly, then recommend from your own knowledge. Check the package on pub.dev first: its latest release date, its Dart and Flutter constraints against `flutter --version`, its publisher, and whether it is marked discontinued.
6. After wiring it up, run `flutter analyze --no-pub` and the tests for that area from `prayer_app/`.

## The list

### Built into Flutter, no package needed

| Task | Use |
| --- | --- |
| Dialogs, menus, selects, switches, text fields | Material widgets, styled only through `PrayerTheme.dark` |
| Haptic response (marking a prayer, snapping a picker, confirming an action) | `HapticFeedback.selectionClick()` for picker and toggle steps, `lightImpact()` for a confirmed action |
| Simple fades, size and color changes | Implicit animations: `AnimatedOpacity`, `AnimatedContainer`, `AnimatedSwitcher`, `TweenAnimationBuilder` |
| Springs and gestures that keep their release speed | `SpringSimulation` and `AnimationController.animateWith`, fed by the drag velocity |
| Long lists | `ListView.builder` or `SliverList.builder` |
| Reordering a list by drag | `ReorderableListView` |
| State shared between screens | `ChangeNotifier` controllers in `lib/state/`, the pattern the app already uses |
| Local storage | `sqflite` for records, `shared_preferences` for settings, both already installed |
| Fonts | The bundled Outfit and Fraunces files declared in `pubspec.yaml`. Never fetch fonts at runtime |

### Packages

| Task | Package |
| --- | --- |
| Toasts and notifications | [toastification](https://pub.dev/packages/toastification), wrapped in one shared helper in `lib/widgets/` |
| Bottom sheets with snap points, a drag handle and a scrim that follows the drag | [smooth_sheets](https://pub.dev/packages/smooth_sheets) |
| Animated numbers (countdowns, streaks, counts) | [animated_flip_counter](https://pub.dev/packages/animated_flip_counter) with `PrayerFonts.tabular` |
| Chained or staggered effects across several widgets | [flutter_animate](https://pub.dev/packages/flutter_animate) |
| One-time code and PIN inputs | [pinput](https://pub.dev/packages/pinput) |
| Line, bar and pie charts | [fl_chart](https://pub.dev/packages/fl_chart). The history heatmap is our own widget, so keep it |
| Loading skeletons | [skeletonizer](https://pub.dev/packages/skeletonizer) |
| SVG icons and artwork | [flutter_svg](https://pub.dev/packages/flutter_svg) |
| Very long lists with variable row heights that must jump to an item | [super_sliver_list](https://pub.dev/packages/super_sliver_list) |

`animated_flip_counter` and `super_sliver_list` had their last releases in 2024. Both still pass pub.dev analysis, but check them against the current Flutter version before adding them.

## Common mismatches to catch

The shared toast and sheet helpers named below don't exist yet. The first task that needs one creates it in `lib/widgets/` and moves the existing call sites onto it, so later screens reuse it.

- A direct `ScaffoldMessenger.of(context).showSnackBar` call, or a toast built from `Overlay` by hand. Use the shared toast helper.
- `showModalBottomSheet` with custom drag code. Use `smooth_sheets` when the sheet needs snap points or tracks the finger; otherwise use the shared sheet helper.
- A number animated by rebuilding a `Text` widget every tick. Use `animated_flip_counter`.
- `ListView(children: items.map(...).toList())` for a list that can grow past a screen. Use a builder.
- A literal `Color(0xFF...)` or `fontSize:` inside a screen. Use the theme tokens.
- An `AnimationController` that is never disposed, or an `Opacity` widget rebuilt every frame instead of `FadeTransition`.
- A tap target smaller than 48 by 48 logical pixels.
- Motion that ignores `MediaQuery.disableAnimationsOf(context)`. Shorten or skip the animation when it is true.
- A second eye-catching effect on a screen that already shows the sky artwork. Keep one standout per screen.
- A new state management or routing package (riverpod, bloc, go_router) added for one screen. Follow the existing controllers and routes unless the user asks for a change.
