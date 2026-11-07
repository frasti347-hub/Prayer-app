# Social blocker quality check

## Findings and changes

- Window-state events include the blocker's own layout, panes, dialogs, and app Activities. Only resolved Activity transitions now replace the tracked foreground app. Screen content retrieval remains disabled.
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

## Limits

These checks establish the observed behavior on this emulator, not hours of uptime or behavior on every Android manufacturer's devices. X was not installed for live testing. Actual supported/unsupported media playback was not exercised in this run. The existing media listener pauses exposed media sessions and reports unsupported playback; it cannot guarantee silence for audio that an app does not expose through Android's media-session controls. Force-stopping the app or revoking Accessibility access prevents enforcement.
