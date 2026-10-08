import '../data/home_artwork.dart';

class HomeArtworkLayout {
  const HomeArtworkLayout({required this.scale, required this.verticalOffset})
    : assert(scale > 0);

  final double scale;
  final double verticalOffset;
}

abstract final class HomeArtworkSettings {
  // Edit each image separately. Scale: 1.0 = original, 1.1 = 10% larger.
  // Vertical offset is in pixels: negative = up, positive = down.
  static const daytime = HomeArtworkLayout(scale: 1.09, verticalOffset: -60.0);

  static const evening = HomeArtworkLayout(scale: 1.03, verticalOffset: -25.0);

  static const nighttime = HomeArtworkLayout(scale: 1.03, verticalOffset: -43.0);

  static HomeArtworkLayout forAsset(String asset) {
    if (asset == HomeArtwork.evening.asset) return evening;
    if (asset == HomeArtwork.night.asset) return nighttime;
    return daytime;
  }
}
