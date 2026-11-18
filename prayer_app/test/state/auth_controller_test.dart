import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_app/state/auth_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_auth_service.dart';

void main() {
  late FakeAuthService service;
  late AuthController controller;
  setUp(() {
    service = FakeAuthService();
    controller = AuthController(service: service);
  });
  tearDown(() async {
    controller.dispose();
    await service.events.close();
  });

  test(
    'email confirmation is reported without inventing a signed-in session',
    () async {
      expect(
        await controller.signUp('person@example.com', 'password123'),
        isTrue,
      );
      expect(service.userId, isNull);
      expect(controller.notice, contains('confirm your account'));
      expect(controller.busy, isFalse);
    },
  );
  test('duplicate submission cannot start a second auth request', () async {
    service.pending = Completer<void>();
    final first = controller.signIn('person@example.com', 'password123');
    expect(controller.busy, isTrue);
    expect(
      await controller.signIn('person@example.com', 'password123'),
      isFalse,
    );
    expect(service.requests, 1);
    service.pending!.complete();
    expect(await first, isTrue);
    expect(controller.busy, isFalse);
  });
  test('auth errors use a safe message and allow retry', () async {
    service.failure = const AuthException(
      'backend details and credentials',
      code: 'invalid_credentials',
    );
    expect(await controller.signIn('person@example.com', 'wrong'), isFalse);
    expect(controller.error, 'The email or password is incorrect.');
    expect(controller.error, isNot(contains('backend details')));
    service.failure = null;
    expect(
      await controller.signIn('person@example.com', 'password123'),
      isTrue,
    );
    expect(controller.error, isNull);
  });
  test('failed recovery never claims that an email was sent', () async {
    service.failure = Exception('network error');
    expect(await controller.sendRecovery('person@example.com'), isFalse);
    expect(controller.notice, isNull);
    service.failure = null;
    expect(await controller.sendRecovery('person@example.com'), isTrue);
    expect(controller.notice, contains('If an account exists'));
  });
  test('Google sign-in establishes a session without a browser notice', () async {
    expect(controller.googleAvailable, isTrue);
    expect(await controller.google(), isTrue);
    expect(service.userId, 'account-a');
    expect(controller.notice, isNull);
    expect(controller.error, isNull);
  });
  test('closing the Google picker is not reported as an error', () async {
    service.pickedGoogleAccount = false;
    expect(await controller.google(), isTrue);
    expect(service.userId, isNull);
    expect(controller.error, isNull);
    expect(controller.notice, isNull);
  });
  test('a failed Google sign-in reports an error and stays signed out', () async {
    service.failure = Exception('network error');
    expect(await controller.google(), isFalse);
    expect(service.userId, isNull);
    expect(controller.error, isNotNull);
  });
  test('Google is unavailable when the service has no client ID', () {
    service.googleAvailable = false;
    expect(controller.googleAvailable, isFalse);
    expect(AuthController().googleAvailable, isFalse);
  });
  test('unconfigured auth fails without pretending to authenticate', () async {
    final absent = AuthController();
    addTearDown(absent.dispose);
    expect(await absent.signIn('person@example.com', 'password123'), isFalse);
    expect(absent.error, contains('unavailable'));
  });
  test('finishing a request after disposal completes without errors', () async {
    service.pending = Completer<void>();
    final disposable = AuthController(service: service);
    final request = disposable.signUp('person@example.com', 'password123');
    disposable.dispose();
    service.pending!.complete();
    expect(await request, isTrue);
  });
}
