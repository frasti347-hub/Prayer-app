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
  test(
    'failed browser launch never reports completed Google sign-in',
    () async {
      service.openedGoogle = false;
      expect(await controller.google(), isFalse);
      expect(controller.notice, isNull);
      expect(controller.error, isNotNull);
    },
  );
  test('unconfigured auth fails without pretending to authenticate', () async {
    final absent = AuthController();
    addTearDown(absent.dispose);
    expect(await absent.signIn('person@example.com', 'password123'), isFalse);
    expect(absent.error, contains('unavailable'));
  });
  test(
    'finishing a request after disposal does not notify listeners',
    () async {
      service.pending = Completer<void>();
      final disposable = AuthController(service: service);
      final request = disposable.signUp('person@example.com', 'password123');
      disposable.dispose();
      service.pending!.complete();
      expect(await request, isTrue);
    },
  );
}
