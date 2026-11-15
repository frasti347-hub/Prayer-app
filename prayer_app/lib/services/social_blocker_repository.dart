import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SocialBlockerApp {
  const SocialBlockerApp({
    required this.package,
    required this.name,
    required this.enabled,
    required this.installed,
  });
  final String package;
  final String name;
  final bool enabled;
  final bool installed;

  factory SocialBlockerApp.fromMap(Map<dynamic, dynamic> value) =>
      SocialBlockerApp(
        package: value['package'] as String,
        name: value['name'] as String,
        enabled: value['enabled'] == true,
        installed: value['installed'] == true,
      );
}

class SocialBlockerStatus {
  SocialBlockerStatus.fromMap(Map<dynamic, dynamic> value)
    : enabled = value['enabled'] == true,
      accessibility = value['accessibility'] == true,
      audioAccess = value['audioAccess'] == true,
      serviceRunning = value['serviceRunning'] == true,
      prayer = value['prayer'] as String?,
      betweenPrayers = value['betweenPrayers'] == true,
      blocked = value['blocked'] == true,
      problem = value['problem'] as String?,
      apps = List.unmodifiable(
        (value['apps'] as List? ?? []).map(
          (app) => SocialBlockerApp.fromMap(app as Map),
        ),
      );

  final bool enabled;
  final bool accessibility;
  final bool audioAccess;
  final bool serviceRunning;
  final String? prayer;

  /// True after sunrise, when no prayer window is open until Dhuhr.
  final bool betweenPrayers;
  final bool blocked;
  final String? problem;
  final List<SocialBlockerApp> apps;

  String get summary {
    if (!enabled) return 'Off · your app selections are saved';
    if (!apps.any((app) => app.enabled)) return 'Choose apps to block';
    if (!accessibility) return 'Setup needed · enable Accessibility';
    if (!serviceRunning) return 'Accessibility service is not connected';
    if (problem != null) return problem!;
    if (prayer == null) {
      return betweenPrayers
          ? 'No prayer window now · blocking resumes at the next prayer'
          : 'Refresh your prayer schedule to start blocking';
    }
    return blocked
        ? '$prayer is not confirmed · selected apps are blocked'
        : '$prayer confirmed · apps unlocked until the next prayer';
  }
}

/// Android preferences are the only configuration store, including while Dart
/// is stopped. Do not mirror these settings in Flutter shared preferences.
class SocialBlockerRepository {
  static const _channel = MethodChannel('prayer_app/social_blocker');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<SocialBlockerStatus> read() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('getStatus');
    if (data == null ||
        data['accessibility'] is! bool ||
        data['audioAccess'] is! bool) {
      throw StateError('Blocker permission status unavailable');
    }
    return SocialBlockerStatus.fromMap(data);
  }

  Future<void> setEnabled(bool enabled) async {
    await _channel.invokeMethod<Object?>('setEnabled', {'enabled': enabled});
  }

  Future<void> setApp(String package, bool enabled) async {
    await _channel.invokeMethod<Object?>('setApp', {
      'package': package,
      'enabled': enabled,
    });
  }

  Future<void> openAccessibility() =>
      _channel.invokeMethod<void>('openAccessibility');
  Future<void> openNotificationAccess() =>
      _channel.invokeMethod<void>('openNotificationAccess');
}
