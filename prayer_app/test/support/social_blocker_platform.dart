import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const socialBlockerChannel = MethodChannel('prayer_app/social_blocker');

/// Complete Android status at the platform boundary for unrelated app journeys.
void mockSocialBlockerPlatform() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        socialBlockerChannel,
        (_) async => {
          'enabled': false,
          'accessibility': false,
          'audioAccess': false,
          'serviceRunning': false,
          'prayer': null,
          'blocked': false,
          'problem': null,
          'apps': [
            {
              'package': 'com.instagram.android',
              'name': 'Instagram',
              'enabled': false,
              'installed': false,
            },
            {
              'package': 'com.twitter.android',
              'name': 'X',
              'enabled': false,
              'installed': false,
            },
            {
              'package': 'com.reddit.frontpage',
              'name': 'Reddit',
              'enabled': false,
              'installed': false,
            },
          ],
        },
      );
}

void clearSocialBlockerPlatform() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(socialBlockerChannel, null);
}
