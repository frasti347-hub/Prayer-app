import 'package:flutter/foundation.dart';

import '../data/home_artwork.dart';

class HomeArtworkLayout {
  const HomeArtworkLayout({required this.scale, required this.verticalLift})
    : assert(scale > 0);

  final double scale;
  final double verticalLift;
}

abstract final class HomeArtworkSettings {
  // Debug preview: null = automatic; choose HomeArtwork.daytime,
  // HomeArtwork.evening, or HomeArtwork.night, then hot reload.
  // Profile and release builds always use the automatic selection.
  static const HomeArtwork? previewArtwork = null;

  static String? get previewAsset => kDebugMode ? previewArtwork?.asset : null;

  // Edit each image separately. Scale: 1.0 = original, 1.1 = 10% larger.
  // Raise verticalLift to move up; lower it to move down (logical pixels).
  // Use 0 for no shift, or negative values to move below the original position.
  static const daytime = HomeArtworkLayout(scale: 1.09, verticalLift: 63.0);

  static const evening = HomeArtworkLayout(scale: 1.1, verticalLift: 28.0);

  static const nighttime = HomeArtworkLayout(scale: 0.99, verticalLift: 55.0);

  // Fraction of the image height over which its bottom edge fades out.
  static const bottomFadeFraction = 0.14;

  static HomeArtworkLayout forAsset(String asset) {
    if (asset == HomeArtwork.evening.asset) return evening;
    if (asset == HomeArtwork.night.asset) return nighttime;
    return daytime;
  }
}
