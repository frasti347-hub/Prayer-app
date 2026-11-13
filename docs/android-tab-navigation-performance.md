# Android tab navigation performance

Switching bottom tabs used full-screen `MaterialPageRoute` animations. The profile comparison points to transition waiting as the main source of the reported delay. The fix uses a shared `PrayerTabRoute` with zero forward and reverse duration for eight tab-root navigation paths. Controllers, refreshes, callbacks, and editor transitions retain their existing behavior.

## Measurements

These results were captured on 22 October 2026 using an API 36 x86_64 Android emulator in profile mode. Each median covers five warm switches. The baseline restores the eight original route constructors against commit `0192617`; both APKs use the same benchmark, manifest, and assets.

| Destination | Before median | Before range | After median | After range |
| --- | ---: | ---: | ---: | ---: |
| Home | 486.1 ms | 485.0 to 487.2 ms | 51.3 ms | 49.3 to 53.0 ms |
| Alarms | 485.0 ms | 474.2 to 500.4 ms | 85.8 ms | 79.5 to 87.4 ms |
| Settings | 485.7 ms | 484.6 to 486.8 ms | 53.4 ms | 53.3 to 85.9 ms |

The metric runs from the test tap until the selected destination has loaded content after a rendered frame. Readiness polling uses 16 ms intervals. Full animation-settle time is separate because it includes Home's sky and ink animations after content becomes usable. The [recorded samples](performance/android-tab-navigation-samples.csv) contain the individual warm-switch measurements.

Both runs passed with 18 switches each and zero captured Dart exceptions. Neither run had a warm build or raster frame above 16.67 ms. No CPU sampling trace was captured.

The benchmark uses real Android services, SQLite, artwork, and theme. It prepares Karachi schedules before timing and reuses the same isolated package data directory. Location services are disabled. Authentication and hosted backend initialization are excluded. First launch and physical-phone performance are outside this result.

## Regression checks

- All 12 directed first-frame tab tests failed before the fix and passed afterward.
- The full Flutter suite passed 217 tests, and static analysis found no issues.
- The release APK built successfully. Its normal application ID, alarm affinity, ARM libraries, and signature were verified.

The benchmark APK uses `com.example.prayer_app.navigation_benchmark`. Its storage assertion runs before opening the database or seeding schedules. This keeps benchmark settings and native alarm state separate from the normal app.

## Repeat the benchmark

Run from `prayer_app/` on an idle emulator. Create and select a disposable Android user, set `$testUser` to its ID, disable that user's location services, and keep the screen awake. Follow the project's [emulator ownership and cleanup workflow](../.claude/skills/verify-prayer/SKILL.md).

```powershell
flutter drive --profile --no-dds -d emulator-5554 --device-user=$testUser --driver=test_driver/navigation_performance_driver.dart --target=integration_test/navigation_performance_test.dart
```

The driver writes JSON to `build/navigation-performance/`. Use the default package-resolution step when switching build modes so Flutter regenerates plugin registration. Restore the original emulator user and remove only the disposable user and benchmark package created for the run.
