import 'dart:convert';

class SupabaseConfig {
  const SupabaseConfig({required this.url, required this.publishableKey});

  static const fromEnvironment = SupabaseConfig(
    url: String.fromEnvironment('SUPABASE_URL'),
    publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );
  static const authRedirectUrl = 'app.praymate://login-callback';

  /// Email sign-in stays hidden until the project has its own SMTP server,
  /// because Supabase's built-in mailer sends only a few emails an hour.
  /// Tests turn it on to cover the email screens.
  static bool emailSignIn = false;

  /// The Google Web OAuth client ID. It is public, not a secret.
  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );
  final String url;
  final String publishableKey;
  bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;
  bool get hasAnyValue => url.isNotEmpty || publishableKey.isNotEmpty;

  void validate() {
    final uri = Uri.tryParse(url);
    final local = uri?.host == 'localhost' || uri?.host == '127.0.0.1';
    if (!isConfigured ||
        uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && local))) {
      throw const FormatException(
        'A valid Supabase URL and publishable key are required.',
      );
    }
    if (publishableKey.startsWith('sb_publishable_')) return;
    // Legacy anon JWTs are valid client keys. Privileged keys must never ship.
    try {
      final parts = publishableKey.split('.');
      if (parts.length == 3) {
        final claims = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        );
        if (claims is Map && claims['role'] == 'anon') return;
      }
    } catch (_) {
      // Report a configuration problem without exposing key contents.
    }
    throw const FormatException(
      'Use a Supabase publishable key or legacy anon key.',
    );
  }
}
