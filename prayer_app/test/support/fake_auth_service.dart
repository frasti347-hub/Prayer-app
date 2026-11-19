import 'dart:async';

import 'package:prayer_app/services/auth_service.dart';

class FakeAuthService implements AuthService {
  @override
  String? userId;
  @override
  DateTime? accountCreatedAt;
  final events = StreamController<SessionEvent>.broadcast(sync: true);
  Object? failure;
  Completer<void>? pending;
  int requests = 0;
  bool needsConfirmation = true;
  bool pickedGoogleAccount = true;
  String? email;
  String? password;
  @override
  Stream<SessionEvent> get sessionEvents => events.stream;

  Future<void> _request() async {
    requests++;
    await pending?.future;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> signIn(String email, String password) async {
    this.email = email;
    this.password = password;
    await _request();
    userId = 'account-a';
    events.add(SessionEvent.signedIn);
  }

  @override
  Future<bool> signUp(String email, String password) async {
    this.email = email;
    this.password = password;
    await _request();
    if (!needsConfirmation) {
      userId = 'account-a';
      events.add(SessionEvent.signedIn);
    }
    return needsConfirmation;
  }

  @override
  bool googleAvailable = true;

  @override
  Future<bool> signInWithGoogle() async {
    await _request();
    if (!pickedGoogleAccount) return false;
    userId = 'account-a';
    events.add(SessionEvent.signedIn);
    return true;
  }

  @override
  Future<void> sendPasswordRecovery(String email) async {
    this.email = email;
    await _request();
  }

  @override
  Future<void> updatePassword(String password) async {
    this.password = password;
    await _request();
  }

  @override
  Future<void> signOut() async {
    await _request();
    userId = null;
    events.add(SessionEvent.signedOut);
  }

  int deletions = 0;

  @override
  Future<void> deleteAccount() async {
    await _request();
    deletions++;
    userId = null;
    events.add(SessionEvent.signedOut);
  }
}
