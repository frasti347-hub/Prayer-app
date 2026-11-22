import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SocialBlockerApp {
  const SocialBlockerApp({
    required this.package,
    required this.name,
    required this.enabled,
    required this.installed,
    this.custom = false,
  });
  final String package;
  final String name;
  final bool enabled;
  final bool installed;

  /// Added by the user from their installed apps, so it can be removed.
  final bool custom;

  factory SocialBlockerApp.fromMap(Map<dynamic, dynamic> value) =>
      SocialBlockerApp(
        package: value['package'] as String,
        name: value['name'] as String,
        enabled: value['enabled'] == true,
        installed: value['installed'] == true,
        custom: value['custom'] == true,
      );
}

/// An installed app the user can add to the blocker.
class InstalledApp {
  const InstalledApp({required this.package, required this.name, this.icon});
  final String package;
  final String name;

  /// The launcher icon as PNG bytes.
  final Uint8List? icon;

  factory InstalledApp.fromMap(Map<dynamic, dynamic> value) => InstalledApp(
    package: value['package'] as String,
    name: value['name'] as String,
    icon: value['icon'] as Uint8List?,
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

  Future<void> addApp(String package) =>
      _channel.invokeMethod<Object?>('addApp', {'package': package});

  Future<void> removeApp(String package) =>
      _channel.invokeMethod<Object?>('removeApp', {'package': package});

  /// Installed apps that can be added, sorted by name. Praymate, the home
  /// screen, the phone app, Settings and the built in apps are left out.
  Future<List<InstalledApp>> installedApps() async {
    final apps = await _channel.invokeListMethod<Object?>('listApps') ?? [];
    return [for (final app in apps) InstalledApp.fromMap(app! as Map)];
  }

  /// Launcher icons as PNG bytes, for the apps that are installed.
  Future<Map<String, Uint8List>> icons(List<String> packages) async {
    final icons = await _channel.invokeMethod<Map<Object?, Object?>>(
      'getIcons',
      {'packages': packages},
    );
    return {
      for (final MapEntry(:key, :value) in (icons ?? const {}).entries)
        if (key is String && value is Uint8List) key: value,
    };
  }

  Future<void> openAccessibility() =>
      _channel.invokeMethod<void>('openAccessibility');
  Future<void> openNotificationAccess() =>
      _channel.invokeMethod<void>('openNotificationAccess');

  /// Switches Praymate's Accessibility service off. Returns false when the
  /// service is not running, and the user must turn it off in Settings.
  Future<bool> releaseAccessibility() async =>
      await _channel.invokeMethod<bool>('releaseAccessibility') ?? false;
}
