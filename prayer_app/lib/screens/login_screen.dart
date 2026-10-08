import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/prayer_theme.dart';
import '../widgets/auth_components.dart';
import 'post_login_screen.dart';
import 'signup_screen.dart';

/// Presentation-only form. Credentials live in memory and are never persisted.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidePassword = true;

  bool get _emailValid =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim());
  bool get _canSubmit =>
      !kReleaseMode || (_emailValid && _password.text.isNotEmpty);

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    // Preview the next screen while authentication is still being built.
    if (!kReleaseMode) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const PostLoginScreen()));
      return;
    }
    showAuthUnavailable(context, 'Sign-in');
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBrand: false,
      children: [
        const SizedBox(height: 48),
        Text(
          'Welcome back.',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 28),
        DecoratedBox(
          decoration: BoxDecoration(
            color: PrayerColors.surface.withValues(alpha: .75),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: PrayerColors.border.withValues(alpha: .65),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: AutofillGroup(
              // These forms cannot authenticate yet, so never offer to save them.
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
                      onPressed: () =>
                          showAuthUnavailable(context, 'Password reset'),
                      child: const Text(
                        'Forgot password?',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  PrimaryAction(
                    label: 'Sign in',
                    onPressed: _canSubmit ? _submit : null,
                  ),
                ],
              ),
            ),
          ),
        ),
        const AuthDivider(),
        const GoogleAction(),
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
