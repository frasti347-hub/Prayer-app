import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';

class AuthController extends ChangeNotifier {
  AuthController({this.service});
  final AuthService? service;
  bool get isConfigured => service != null;
  bool busy = false;
  String? error;
  String? notice;
  bool _disposed = false;

  Future<bool> _run(Future<void> Function(AuthService) action) async {
    if (_disposed || busy) return false;
    error = null;
    notice = null;
    final auth = service;
    if (auth == null) {
      error = 'Account services are unavailable. Please try again later.';
      notifyListeners();
      return false;
    }
    busy = true;
    notifyListeners();
    try {
      await action(auth);
      return true;
    } catch (failure) {
      if (!_disposed) error = _message(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> signIn(String email, String password) =>
      _run((auth) => auth.signIn(email, password));
  Future<bool> signUp(String email, String password) => _run((auth) async {
    final needsConfirmation = await auth.signUp(email, password);
    if (!_disposed && needsConfirmation) {
      notice = 'Check your email to confirm your account, then sign in.';
    }
  });
  Future<bool> google() => _run((auth) async {
    if (!await auth.signInWithGoogle()) {
      throw StateError('Browser did not open.');
    }
    if (!_disposed) notice = 'Complete sign-in in your browser.';
  });
  Future<bool> sendRecovery(String email) => _run((auth) async {
    await auth.sendPasswordRecovery(email);
    if (!_disposed) notice = 'If an account exists for this email, a password reset link has been sent.';
  });
  Future<bool> updatePassword(String password) =>
      _run((auth) => auth.updatePassword(password));
  Future<bool> signOut() => _run((auth) => auth.signOut());

  static String _message(Object error) {
    if (error is ArgumentError) return error.message.toString();
    if (error is AuthException) {
      return switch (error.code) {
        'invalid_credentials' => 'The email or password is incorrect.',
        'email_not_confirmed' => 'Confirm your email before signing in.',
        'user_already_exists' =>
          'An account already exists for this email. Sign in instead.',
        'weak_password' => 'Choose a stronger password and try again.',
        'over_email_send_rate_limit' || 'over_request_rate_limit' =>
          'Too many attempts. Please wait before trying again.',
        'otp_expired' => 'This link has expired. Request a new one.',
        _ => 'Could not complete this request. Please try again.',
      };
    }
    return 'Could not connect to account services. Please try again.';
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
