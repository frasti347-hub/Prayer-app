# Prayer history

History shows a dated grid of five daily prayer outcomes, loads older days, and summarizes missed prayers. Debug test responses have a separate local history view.

## Sub-features

- HI1 opens account history through the History tab and Today's `N of 5 prayed` link, and returns through Today navigation.
- HI2 shows five labelled prayer columns, outcome labels, and missed-prayer totals. There is no legend.
- HI3 loads older dates while keeping column headings in place, and exposes a retry after loading fails.
- HI4 keeps the `Test history` page separate from account history.

## How to get to it (user POV)

Choose `History` in bottom navigation, or the `N of 5 prayed` link with a chevron beside Today's `Today` heading (`Key('home-grid-region')`). Its navigation accessibility label is `Prayer grid`. In debug `Alarm test tools`, choose `View test history` for local test entries. Return through `Today`, whose accessibility label is `Home`.

## Driving it with Flutter and the Android runner

Preconditions: resolved Flutter packages for fixture tests. The Android test-history path needs the parent skill's exclusive API 33+ emulator. Real account history additionally needs a signed-in test account and recorded outcomes; the runner does not seed those.

- Run `flutter test --no-pub test/heatmap_screen_test.dart test/state/heatmap_controller_test.dart`. The first entry recipe taps the History tab's grid icon (`Icons.grid_view_rounded`) and `Key('home-grid-region')` separately, requires the history screen, and returns Home after each.
- In the fixture, require `Key('history-column-headings')`, `Key('history-grid')`, five labelled prayer columns, and `Missed prayers in the last 30 days`. `Not recorded` is only a cell's semantic label and tooltip, so a text finder must not find it. Dated cells have keys such as `history-cell-2026-10-16-fajr`.
- The pagination recipe drags the reversed date grid to reveal older rows. Require a second page, 60 days, fixed heading position, and `Missed prayers in the last 60 days` with counts derived from the loaded records. A missing result is a failure, not an empty-history pass.
- Run `python tool/verify.py --android emulator-5554` for the real debug test-history path. After responding to the alarm, it chooses `View test history`, requires the `Test history` page subtitle, captures PNG/XML, and checks the durable row in `saved-data.db`. See [alarms](alarms.md) for the preceding actions.
- For live account history, open both Today entry points, inspect dated labelled outcomes, load older dates, and return Today. Record a prior alarm response and verify its date/prayer/outcome in both local data and account history. This path is not automated by the current runner.

## Gotchas

- History starts at the account's creation day, so a new account shows fewer than 30 days, for example `Missed prayers in the last 13 days`.
- The empty Android user has no account outcomes. Missing account/history data must be reported as an unmet precondition.
- The host fixtures replace page loading at the existing service boundary. They do not prove hosted reads, authentication, or actual network retry.
- Test history is local and must not upload. It cannot stand in for account history or count as proof of its alternate entry points.
- A final grid screenshot does not prove pagination or persistence. Retain the action and a second state/data observation.
