import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/config/supabase_config.dart';

void main() {
  test('accepts publishable configuration and identifies missing values', () {
    const valid = SupabaseConfig(
      url: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test',
    );
    expect(valid.isConfigured, isTrue);
    valid.validate();
    const absent = SupabaseConfig(url: '', publishableKey: '');
    expect(absent.hasAnyValue, isFalse);
    expect(absent.validate, throwsFormatException);
    const partial = SupabaseConfig(
      url: 'https://example.supabase.co',
      publishableKey: '',
    );
    expect(partial.hasAnyValue, isTrue);
    expect(partial.validate, throwsFormatException);
  });
  test('rejects service-role and secret keys and insecure remote endpoints', () {
    final privilegedJwt =
        'header.${base64Url.encode(utf8.encode(jsonEncode({'role': 'service_role'})))}.signature';
    for (final key in ['sb_secret_private', privilegedJwt, 'malformed']) {
      expect(
        SupabaseConfig(
          url: 'https://example.supabase.co',
          publishableKey: key,
        ).validate,
        throwsFormatException,
      );
    }
    expect(
      const SupabaseConfig(
        url: 'http://example.supabase.co',
        publishableKey: 'sb_publishable_test',
      ).validate,
      throwsFormatException,
    );
    const SupabaseConfig(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'sb_publishable_test',
    ).validate();
  });
  test('supports legacy anon keys without accepting privileged JWTs', () {
    final anon =
        'header.${base64Url.encode(utf8.encode(jsonEncode({'role': 'anon'})))}.signature';
    SupabaseConfig(
      url: 'https://example.supabase.co',
      publishableKey: anon,
    ).validate();
  });
}
