import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import 'auth_service.dart';
import 'prayer_history_service.dart';

abstract final class BackendServices {
  static AuthService? auth;
  static PrayerHistoryService? history;
  static bool initializationFailed = false;

  static Future<void> initialize(SupabaseConfig config) async {
    auth = null;
    history = null;
    initializationFailed = false;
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
      auth = SupabaseAuthService(instance.client);
      history = SupabasePrayerHistoryService(instance.client);
      initializationFailed = false;
    } catch (_) {
      // Never log configuration values, credentials, or session tokens.
      initializationFailed = true;
    }
  }
}
