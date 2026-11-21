import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prayer_app/config/supabase_config.dart';
import 'package:prayer_app/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/supabase_fixture.dart';

void main() {
  late SupabaseClient client;
  late SupabaseAuthService auth;
  final requests = <http.Request>[];
  var confirmationRequired = false;
  var deleteAllowed = false;
  var logoutFails = false;
  setUp(() {
    requests.clear();
    confirmationRequired = false;
    deleteAllowed = false;
    logoutFails = false;
    client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: TestPkceStorage(),
      ),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/rpc/delete_own_account')) {
          if (deleteAllowed) return http.Response('', 204, request: request);
          return http.Response(
            jsonEncode({
              'code': 'PGRST202',
              'message': 'Could not find the function',
            }),
            404,
            request: request,
          );
        }
        if (request.url.path.endsWith('/logout') && logoutFails) {
          return http.Response('{}', 500, request: request);
        }
        if (request.url.path.endsWith('/logout') ||
            request.url.path.endsWith('/recover')) {
          return http.Response('{}', 200);
        }
        if (request.url.path.endsWith('/signup') && confirmationRequired) {
          return http.Response(jsonEncode(sessionJson()['user']), 200);
        }
        return http.Response(jsonEncode(sessionJson()), 200);
      }),
    );
    auth = SupabaseAuthService(client);
  });
  tearDown(() => client.dispose());

  test(
    'account creation time comes from the restored authenticated user',
    () async {
      expect(auth.accountCreatedAt, isNull);
      await restoreTestSession(client);
      expect(auth.accountCreatedAt, DateTime.utc(2026, 10, 18));
      await auth.signOut();
      expect(auth.accountCreatedAt, isNull);
    },
  );

  test(
    'email sign-in sends trimmed email and establishes the returned user',
    () async {
      await auth.signIn(' person@example.com ', 'password123');
      expect(auth.userId, accountA);
      final body = jsonDecode(requests.single.body) as Map;
      expect(body['email'], 'person@example.com');
      expect(body['password'], 'password123');
      expect(requests.single.url.queryParameters['grant_type'], 'password');
    },
  );
  test(
    'sign-up preserves confirmation requirement and callback address',
    () async {
      confirmationRequired = true;
      expect(await auth.signUp('person@example.com', 'password123'), isTrue);
      expect(auth.userId, isNull);
      expect(
        requests.single.url.queryParameters['redirect_to'],
        SupabaseConfig.authRedirectUrl,
      );
    },
  );
  test('invalid credentials are rejected before a network request', () async {
    await expectLater(
      auth.signIn('invalid', 'password123'),
      throwsArgumentError,
    );
    await expectLater(
      auth.signUp('person@example.com', 'short'),
      throwsArgumentError,
    );
    expect(requests, isEmpty);
  });
  test(
    'recovery sends the app callback and password updates require a session',
    () async {
      await auth.sendPasswordRecovery('person@example.com');
      expect(
        requests.single.url.queryParameters['redirect_to'],
        SupabaseConfig.authRedirectUrl,
      );
      await expectLater(auth.updatePassword('password123'), throwsStateError);
      expect(requests, hasLength(1));
    },
  );
  test(
    'Google sign-in exchanges the picked account ID token for a session',
    () async {
      String? audience;
      final google = SupabaseAuthService(
        client,
        googleWebClientId: 'web-client',
        googleIdToken: (serverClientId) async {
          audience = serverClientId;
          return 'google-id-token';
        },
      );
      expect(google.googleAvailable, isTrue);
      expect(await google.signInWithGoogle(), isTrue);
      expect(audience, 'web-client');
      expect(google.userId, accountA);
      final request = requests.single;
      expect(request.url.queryParameters['grant_type'], 'id_token');
      final body = jsonDecode(request.body) as Map;
      expect(body['provider'], 'google');
      expect(body['id_token'], 'google-id-token');
    },
  );
  test(
    'closing the Google picker sends nothing and stays signed out',
    () async {
      final google = SupabaseAuthService(
        client,
        googleWebClientId: 'web-client',
        googleIdToken: (_) async => null,
      );
      expect(await google.signInWithGoogle(), isFalse);
      expect(google.userId, isNull);
      expect(requests, isEmpty);
    },
  );
  test('Google sign-in without a client ID never opens the picker', () async {
    var opened = false;
    final google = SupabaseAuthService(
      client,
      googleIdToken: (_) async {
        opened = true;
        return 'google-id-token';
      },
    );
    expect(google.googleAvailable, isFalse);
    await expectLater(google.signInWithGoogle(), throwsStateError);
    expect(opened, isFalse);
    expect(requests, isEmpty);
  });
  test(
    'sign-out clears the current session and emits the sign-out event',
    () async {
      await restoreTestSession(client);
      final event = auth.sessionEvents.first;
      await auth.signOut();
      expect(await event, SessionEvent.signedOut);
      expect(auth.userId, isNull);
    },
  );
  test(
    'a server refusal to delete reports its code and keeps the session',
    () async {
      await restoreTestSession(client);
      await expectLater(
        auth.deleteAccount(),
        throwsA(
          isA<AccountServerException>().having(
            (error) => error.code,
            'code',
            'PGRST202',
          ),
        ),
      );
      expect(auth.userId, accountA);
    },
  );
  for (final failingLogout in [false, true]) {
    test(
      'a deleted account is signed out on this phone'
      '${failingLogout ? ' even when the logout call fails' : ''}',
      () async {
        deleteAllowed = true;
        logoutFails = failingLogout;
        await restoreTestSession(client);
        final event = auth.sessionEvents.first;
        await auth.deleteAccount();
        expect(await event, SessionEvent.signedOut);
        expect(auth.userId, isNull);
        expect(
          requests.map((request) => request.url.path),
          contains(endsWith('/logout')),
        );
      },
    );
  }
}
