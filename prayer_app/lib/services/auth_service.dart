import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';

enum SessionEvent { signedIn, signedOut, passwordRecovery }

abstract interface class AuthService {
  String? get userId;
  DateTime? get accountCreatedAt;
  Stream<SessionEvent> get sessionEvents;
  Future<void> signIn(String email, String password);
  Future<bool> signUp(String email, String password);
  Future<bool> signInWithGoogle();
  Future<void> sendPasswordRecovery(String email);
  Future<void> updatePassword(String password);
  Future<void> signOut();

  /// Permanently deletes the signed-in account and its prayer history on the
  /// server, then signs out.
  Future<void> deleteAccount();
}

bool isValidEmail(String value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

void validatePassword(String password) {
  if (password.length < 8) {
    throw ArgumentError('Use a password with at least 8 characters.');
  }
}

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this.client);
  final SupabaseClient client;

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
  Future<bool> signInWithGoogle() => client.auth.signInWithOAuth(
    OAuthProvider.google,
    redirectTo: SupabaseConfig.authRedirectUrl,
  );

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
  Future<void> signOut() => client.auth.signOut();

  @override
  Future<void> deleteAccount() async {
    if (userId == null) throw StateError('A signed-in account is required.');
    await client.rpc<void>('delete_own_account');
    try {
      await client.auth.signOut();
    } catch (_) {
      // The account is already gone. signOut clears the local session before
      // its network call, so a failed call leaves nothing signed in.
    }
  }
}
