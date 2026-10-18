import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

const accountA = '11111111-1111-4111-8111-111111111111';
const accountB = '22222222-2222-4222-8222-222222222222';

class TestPkceStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}

Map<String, dynamic> sessionJson([String user = accountA]) {
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode({'sub': user, 'role': 'authenticated', 'exp': 4102444800}),
        ),
      )
      .replaceAll('=', '');
  return {
    'access_token': 'eyJhbGciOiJIUzI1NiJ9.$payload.test-signature',
    'refresh_token': 'test-refresh-token',
    'token_type': 'bearer',
    'expires_in': 3600,
    'user': {
      'id': user,
      'aud': 'authenticated',
      'role': 'authenticated',
      'email': 'person@example.com',
      'created_at': '2026-10-18T00:00:00Z',
      'app_metadata': {},
      'user_metadata': {},
    },
  };
}

Future<void> restoreTestSession(
  SupabaseClient client, [
  String user = accountA,
]) async {
  await client.auth.recoverSession(jsonEncode(sessionJson(user)));
}
