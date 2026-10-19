import 'package:prayer_app/data/prayer_values.dart';
import 'package:prayer_app/state/home_controller.dart';

// Example data for tests and image previews only; never writes the app database.
class HomeFixture extends HomeController {
  HomeFixture() : super(clock: () => DateTime(2026, 10, 8, 17)) {
    today = [
      HomePrayer(
        name: PrayerName.fajr,
        effectiveTime: DateTime(2026, 10, 8, 5, 3),
        status: PrayerStatus.confirmed,
        responseBucket: ResponseBucket.brightGreen,
      ),
      HomePrayer(
        name: PrayerName.dhuhr,
        effectiveTime: DateTime(2026, 10, 8, 14, 12),
        status: PrayerStatus.confirmed,
        responseBucket: ResponseBucket.yellow,
      ),
      HomePrayer(
        name: PrayerName.asr,
        effectiveTime: DateTime(2026, 10, 8, 16, 20),
      ),
      HomePrayer(
        name: PrayerName.maghrib,
        effectiveTime: DateTime(2026, 10, 8, 18, 3),
      ),
      HomePrayer(
        name: PrayerName.isha,
        effectiveTime: DateTime(2026, 10, 8, 20),
      ),
    ];
    nextPrayer = today[3];
  }

  @override
  Future<void> refresh({bool updateLocation = false}) async {}

  @override
  void tick() {}

  void setTime(DateTime time) {
    now = time;
    notifyListeners();
  }
}
