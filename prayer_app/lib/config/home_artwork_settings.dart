import '../data/home_artwork.dart';

class HomeArtworkLayout {
  const HomeArtworkLayout({required this.scale, required this.moveUp})
    : assert(scale > 0);

  final double scale;
  final double moveUp;
}

abstract final class HomeArtworkSettings {
  // EDIT THESE VALUES, then save and hot reload the app to see the result.
  // Choose the image: 0 = automatic, 1 = day, 2 = evening, 3 = night,
  // 4 = dawn.
  // Set this back to 0 when you finish adjusting the images.
  static const int imageMode = 0;

  // Bottom fade into the background above the UI below the image.
  // Larger = a taller, softer fade. 0 = no additional image-edge fade.
  // Measured in logical pixels before image scaling; follows the image.
  static const double bottomFadeHeight = 104.0;

  // Adjust each image separately:
  // scale: 1.0 = original size, 1.1 = 10% larger. Must be greater than 0.
  // moveUp: larger numbers move UP; smaller numbers move DOWN.
  // Measured in logical pixels: 0 = no shift, 60 = 60 up, -20 = 20 down.
  static const dawn = HomeArtworkLayout(scale: 1.0, moveUp: 0.0);

  static const daytime = HomeArtworkLayout(scale: 1.0, moveUp: 0.0);

  static const evening = HomeArtworkLayout(scale: 1.0, moveUp: 0.0);

  static const nighttime = HomeArtworkLayout(scale: 1.0, moveUp: 0.0);

  static String selectAsset(String automaticAsset) => switch (imageMode) {
    1 => HomeArtwork.daytime.asset,
    2 => HomeArtwork.evening.asset,
    3 => HomeArtwork.night.asset,
    4 => HomeArtwork.dawn.asset,
    _ => automaticAsset,
  };

  static HomeArtworkLayout forAsset(String asset) {
    if (asset == HomeArtwork.dawn.asset) return dawn;
    if (asset == HomeArtwork.evening.asset) return evening;
    if (asset == HomeArtwork.night.asset) return nighttime;
    return daytime;
  }
}
