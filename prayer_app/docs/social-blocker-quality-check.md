# Social blocker quality check

## Findings and changes

- Window-state events include the blocker's own layout, panes, dialogs, and app Activities. The initial Activity-event filter was subsequently replaced with focused application-window reconciliation for reliable Recents switching.
- Reddit and Instagram can open a Google credential chooser after launch. Translucent/floating Activities from another package now retain the underlying blocked app. Home and PrayerApp explicitly remain exits.
- Accessibility feedback interruption no longer clears the tracked app or removes enforcement.
- Unlock can report the same Activity after the unlock broadcast. Repeated Activity events now reapply the cached lock decision without reading the database again.
- App selections survive an off/on toggle instead of all becoming enabled again.
- Unavailable prayer data retries every five seconds while monitoring is active. The existing policy still pauses blocking when prayer data cannot safely determine a valid window.
- Launcher visibility covers both ordinary launchable apps and the Home app. Event batching is disabled so an Activity event is not replaced by a subsequent pane event.

## Verification

- Full Flutter suite: 262 tests passed.
- Android debug APK built with `--dart-define-from-file=.env`.
- Native social-blocker instrumentation passed, including prayer confirmation, missed prayers, all prayer windows, Fajr sunrise, invalid schedules, selection retention, interruption, Activity classification, and credential chooser classification.
- Live Pixel 10 Pro emulator: overlays stayed present for 30 seconds each over Instagram and Reddit, checked at 2, 10, 20, and 30 seconds.
- Live Home and Settings transitions removed the overlay; returning to a selected app restored it.
- Live screen-off removed the overlay; unlock restored it over the selected app.
- Opening and closing the notification shade retained enforcement.
- Launching PrayerApp removed the overlay so prayer confirmation remained accessible.
- Independent review found no remaining high or medium issues in the reviewed changes.

## Recents follow-up

The initial fix still trusted the last Activity event. Captured Android logs showed a launcher event arriving after Instagram resumed, leaving enforcement incorrectly attached to the launcher. The implementation now subscribes to system window changes and selects the actually focused application window. Window IDs and package identifiers are cached; an uncached application window is identified only through its root's package name. Text, controls, screenshots, and descendant nodes are not inspected. Android nevertheless requires the broader Accessibility window-content capability for window metadata; both the in-app disclosure and Android service description now explain that grant.

Transient dialog ownership is retained across task switches, including Reddit's Google credential chooser, where the underlying Reddit window is not always exposed as an interactive window. Newly restored windows whose identifiers are temporarily unavailable receive bounded retries. If an app entirely omits its application window from Accessibility metadata, its validated non-Home Activity event is used as a fallback. Late launcher events cannot overwrite that fallback; Home must appear as the focused application window to clear it. Home remains an exit.

Live checks selected existing Instagram and Reddit task cards from Recents. The Reddit test confirmed Google's credential chooser was the resumed Activity while the overlay still covered its associated Reddit task. Regression checks also cover focus selection independently of window enumeration order. Flutter's full suite still passed (262 tests).

## Adding more social apps

Enforcement, focused-window selection, dialog ownership, and media-session filtering use selected package identifiers rather than special cases for Instagram, Reddit, or X. Regression checks cover an arbitrary future package, an unrelated unselected package, unlock after prayer confirmation, and a registered framework Activity. Registered framework Activity classes are accepted through component lookup; generic view and dialog events remain rejected.

To add an app, register its actual Android package and label in `SocialBlockerConfig.apps`. The settings list and preferences are derived from that catalog. Existing users must select the new app explicitly; adding it does not silently enable it. Android package visibility currently covers launchable applications; add an explicit manifest `<queries><package ... /></queries>` entry for non-launchable companion packages or variants when needed. Separate Android packages (including Lite, regional, or cloned variants) must be registered separately.

Each new app still needs a live icon-launch and Recents check, including any external login/permission dialogs. No generic implementation establishes compatibility with every future app, clone/work profile, manufacturer customization, or unsupported media player without that validation. Browser websites are outside this package-based mechanism.

## Device and playback limits

These checks establish the observed behavior on this emulator, not hours of uptime or behavior on every Android manufacturer's devices. X was not installed for live testing. Actual supported/unsupported media playback was not exercised in this run. The existing media listener pauses exposed media sessions and reports unsupported playback; it cannot guarantee silence for audio that an app does not expose through Android's media-session controls. Force-stopping the app or revoking Accessibility access prevents enforcement.
