import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/prayer_theme.dart';
import '../widgets/auth_components.dart';
import '../widgets/prayer_components.dart';
import '../state/auth_controller.dart';
import '../services/auth_service.dart';
import '../services/backend_services.dart';
import 'password_recovery_screen.dart';
import 'post_login_screen.dart';
import 'signup_screen.dart';

/// Credentials remain in the form and are passed directly to the auth service.
class LoginScreen extends StatefulWidget {
  const LoginScreen({this.controller, super.key});
  final AuthController? controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;
  late final AuthController _auth;

  @override
  void initState() {
    super.initState();
    _auth = widget.controller ?? AuthController(service: BackendServices.auth);
  }

  bool get _emailValid => isValidEmail(_email.text);
  bool get _preview =>
      !kReleaseMode &&
      !_auth.isConfigured &&
      !BackendServices.initializationFailed;
  bool get _canSubmit =>
      !_auth.busy && (_preview || (_emailValid && _password.text.isNotEmpty));

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    if (widget.controller == null) _auth.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    // Preview the next screen while authentication is still being built.
    if (_preview) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const PostLoginScreen()));
      return;
    }
    final success = await _auth.signIn(_email.text, _password.text);
    if (success && mounted) TextInput.finishAutofillContext();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _auth,
      builder: (context, _) => AuthScaffold(
        children: [
          const SizedBox(height: 36),
          const PrayerEyebrow('Return to your rhythm'),
          const SizedBox(height: 12),
          Text(
            'Welcome back.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 10),
          const Text('A little intention. Every single day.'),
          const SizedBox(height: 28),
          DecoratedBox(
            decoration: BoxDecoration(
              color: PrayerColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: PrayerColors.border.withValues(alpha: .65),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: AutofillGroup(
                // Save only after successful authentication, never on navigation.
                onDisposeAction: AutofillContextAction.cancel,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _FieldLabel('Email address'),
                    Semantics(
                      label: 'Email address',
                      child: TextField(
                        key: const Key('email-field'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        autocorrect: false,
                        textCapitalization: TextCapitalization.none,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'you@example.com',
                          prefixIcon: const Icon(
                            Icons.mail_outline_rounded,
                            size: 19,
                          ),
                          errorText: _email.text.isNotEmpty && !_emailValid
                              ? 'Enter a valid email address.'
                              : null,
                          errorMaxLines: 2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _FieldLabel('Password'),
                    Semantics(
                      label: 'Password',
                      child: TextField(
                        key: const Key('password-field'),
                        controller: _password,
                        obscureText: _hidePassword,
                        enableSuggestions: false,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Enter your password',
                          prefixIcon: const Icon(
                            Icons.lock_outline_rounded,
                            size: 19,
                          ),
                          suffixIcon: IconButton(
                            tooltip: _hidePassword
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () =>
                                setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(
                              _hidePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _auth.busy
                            ? null
                            : () {
                                if (!_auth.isConfigured) {
                                  showAuthUnavailable(
                                    context,
                                    'Password reset',
                                  );
                                  return;
                                }
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => PasswordRecoveryScreen(
                                      initialEmail: _email.text,
                                      controllerService: _auth.service,
                                    ),
                                  ),
                                );
                              },
                        child: const Text(
                          'Forgot password?',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AuthFeedback(error: _auth.error, notice: _auth.notice),
                    PrimaryAction(
                      label: _auth.busy ? 'Signing in...' : 'Sign in',
                      onPressed: _canSubmit ? _submit : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const AuthDivider(),
          GoogleAction(
            enabled: !_auth.busy,
            onPressed: _auth.isConfigured ? () => _auth.google() : null,
          ),
          const SizedBox(height: 20),
          const Spacer(),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('New to Prayer?'),
              TextButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const SignupScreen()),
                ),
                child: const Text('Create an account'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(
      label,
      style: const TextStyle(
        color: PrayerColors.text,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}
