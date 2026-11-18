import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/supabase_config.dart';
import 'auth_service.dart';
import 'prayer_history_service.dart';
import 'history_page_cache.dart';

abstract final class BackendServices {
  static AuthService? auth;
  static PrayerHistoryService? history;
  static HistoryPageCache? _historyPages;
  static PrayerHistoryService? _cachedService;
  static AuthService? _cachedAuth;
  static SharedPreferences? _preferences;

  static HistoryPageCache? get historyPages {
    final service = history;
    if (service == null) {
      _historyPages = null;
      _cachedService = null;
      return null;
    }
    if (!identical(_cachedService, service) || !identical(_cachedAuth, auth)) {
      _cachedService = service;
      _cachedAuth = auth;
      _historyPages = HistoryPageCache(
        loadPage: service.loadPage,
        userId: () => auth?.userId,
        preferences: _preferences,
      );
    }
    return _historyPages;
  }

  /// Deletes the signed-in account on the server, then this phone's cached
  /// copy of its prayer history.
  static Future<void> deleteAccount() async {
    final service = auth;
    final user = service?.userId;
    if (service == null || user == null) {
      throw StateError('A signed-in account is required.');
    }
    await service.deleteAccount();
    try {
      await historyPages?.forget(user);
    } catch (_) {
      // The account is already deleted. A leftover cache entry is keyed to
      // that deleted account and is never shown to another one.
    }
  }

  static Future<void> initialize(SupabaseConfig config) async {
    auth = null;
    history = null;
    if (!config.hasAnyValue) return;
    try {
      config.validate();
      final instance = await Supabase.initialize(
        url: config.url,
        publishableKey: config.publishableKey,
        debug: false,
        postgrestOptions: const PostgrestClientOptions(
          retryEnabled: false,
          requestTimeout: Duration(seconds: 20),
        ),
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
      auth = SupabaseAuthService(
        instance.client,
        googleWebClientId: SupabaseConfig.googleWebClientId,
      );
      history = SupabasePrayerHistoryService(instance.client);
      try {
        _preferences = await SharedPreferences.getInstance();
      } catch (_) {
        _preferences = null;
      }
    } catch (_) {
      // Never log configuration values, credentials, or session tokens.
    }
  }
}
