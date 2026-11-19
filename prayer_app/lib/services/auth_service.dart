import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';

enum SessionEvent { signedIn, signedOut, passwordRecovery }

abstract interface class AuthService {
  String? get userId;
  DateTime? get accountCreatedAt;
  Stream<SessionEvent> get sessionEvents;
  Future<void> signIn(String email, String password);
  Future<bool> signUp(String email, String password);
  bool get googleAvailable;

  /// False means the person closed the Google account picker.
  Future<bool> signInWithGoogle();
  Future<void> sendPasswordRecovery(String email);
  Future<void> updatePassword(String password);
  Future<void> signOut();

  /// Permanently deletes the signed-in account and its prayer history on the
  /// server, then signs out.
  Future<void> deleteAccount();
}

/// The server received an account request and refused or failed it, so the
/// connection is not the cause. [code] is the PostgREST or PostgreSQL code.
class AccountServerException implements Exception {
  const AccountServerException(this.code);
  final String? code;

  @override
  String toString() => 'AccountServerException($code)';
}

bool isValidEmail(String value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

void validatePassword(String password) {
  if (password.length < 8) {
    throw ArgumentError('Use a password with at least 8 characters.');
  }
}

/// Returns an ID token issued to [serverClientId], or null when the person
/// closes the account picker.
typedef GoogleIdTokenSource = Future<String?> Function(String serverClientId);

Future<void>? _googleReady;

/// Shows Android's Credential Manager account sheet.
Future<String?> pickGoogleIdToken(String serverClientId) async {
  final google = GoogleSignIn.instance;
  // The plugin allows only one initialize call per process, so a nonce could
  // not change per request. Without one, Supabase still checks the token's
  // audience and expiry, and a captured token stays valid for about an hour.
  try {
    await (_googleReady ??= google.initialize(serverClientId: serverClientId));
  } catch (_) {
    _googleReady = null;
    rethrow;
  }
  try {
    final token = (await google.authenticate()).authentication.idToken;
    if (token == null) throw StateError('Google returned no ID token.');
    return token;
  } on GoogleSignInException catch (error) {
    // Credential Manager also reports a wrong SHA-1 or a missing Android
    // client as canceled, so name the code while debugging setup.
    if (kDebugMode) debugPrint('Google sign-in ended: ${error.code.name}');
    if (error.code == GoogleSignInExceptionCode.canceled) return null;
    rethrow;
  }
}

/// Clears the Google account choice so the next sign-in asks again.
Future<void> _forgetGoogleAccount() async {
  if (_googleReady == null) return;
  try {
    await GoogleSignIn.instance.signOut();
  } catch (_) {
    // The Supabase session is already gone, which is what signs the person out.
  }
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(
    this.client, {
    this.googleWebClientId = '',
    this._googleIdToken = pickGoogleIdToken,
  });
  final SupabaseClient client;

  /// The Web OAuth client that Supabase verifies Google ID tokens against.
  final String googleWebClientId;
  final GoogleIdTokenSource _googleIdToken;

  @override
  String? get userId => client.auth.currentUser?.id;

  @override
  DateTime? get accountCreatedAt =>
      DateTime.tryParse(client.auth.currentUser?.createdAt ?? '');

  @override
  Stream<SessionEvent> get sessionEvents => client.auth.onAuthStateChange
      .where(
        (state) => const [
          AuthChangeEvent.signedIn,
          AuthChangeEvent.signedOut,
          AuthChangeEvent.passwordRecovery,
        ].contains(state.event),
      )
      .map(
        (state) => switch (state.event) {
          AuthChangeEvent.signedOut => SessionEvent.signedOut,
          AuthChangeEvent.passwordRecovery => SessionEvent.passwordRecovery,
          _ => SessionEvent.signedIn,
        },
      );

  static String _email(String email) {
    if (!isValidEmail(email)) {
      throw ArgumentError('Enter a valid email address.');
    }
    return email.trim();
  }

  @override
  Future<void> signIn(String email, String password) async {
    if (password.isEmpty) throw ArgumentError('Enter your password.');
    await client.auth.signInWithPassword(
      email: _email(email),
      password: password,
    );
  }

  /// True means email confirmation is still required, not an active session.
  @override
  Future<bool> signUp(String email, String password) async {
    validatePassword(password);
    final response = await client.auth.signUp(
      email: _email(email),
      password: password,
      emailRedirectTo: SupabaseConfig.authRedirectUrl,
    );
    return response.session == null;
  }

  @override
  bool get googleAvailable => googleWebClientId.isNotEmpty;

  @override
  Future<bool> signInWithGoogle() async {
    if (!googleAvailable) {
      throw StateError('Google sign-in is not configured.');
    }
    final idToken = await _googleIdToken(googleWebClientId);
    if (idToken == null) return false;
    await client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
    return true;
  }

  @override
  Future<void> sendPasswordRecovery(String email) =>
      client.auth.resetPasswordForEmail(
        _email(email),
        redirectTo: SupabaseConfig.authRedirectUrl,
      );

  @override
  Future<void> updatePassword(String password) async {
    validatePassword(password);
    if (userId == null) throw StateError('A recovery session is required.');
    await client.auth.updateUser(UserAttributes(password: password));
  }

  @override
  Future<void> signOut() async {
    await client.auth.signOut();
    await _forgetGoogleAccount();
  }

  @override
  Future<void> deleteAccount() async {
    if (userId == null) throw StateError('A signed-in account is required.');
    try {
      await client.rpc<void>('delete_own_account');
    } on PostgrestException catch (error) {
      throw AccountServerException(error.code);
    }
    try {
      await client.auth.signOut();
    } catch (_) {
      // The account is already gone. signOut clears the local session before
      // its network call, so a failed call leaves nothing signed in.
    }
    await _forgetGoogleAccount();
  }
}
