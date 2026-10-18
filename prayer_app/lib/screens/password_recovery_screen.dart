import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/backend_services.dart';
import '../state/auth_controller.dart';
import '../widgets/auth_components.dart';
import '../widgets/prayer_components.dart';

class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({
    this.initialEmail = '',
    this.updatePassword = false,
    this.controllerService,
    this.onPasswordSaved,
    super.key,
  });
  final String initialEmail;
  final bool updatePassword;
  final AuthService? controllerService;
  final VoidCallback? onPasswordSaved;

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _email;
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  late final AuthController _auth;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail);
    _auth = AuthController(
      service: widget.controllerService ?? BackendServices.auth,
    );
  }

  Future<void> _submit() async {
    if (_auth.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (widget.updatePassword) {
      if (await _auth.updatePassword(_password.text) && mounted) {
        _password.clear();
        _confirmation.clear();
        widget.onPasswordSaved?.call();
      }
    } else {
      await _auth.sendRecovery(_email.text);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _auth,
    builder: (context, _) => AuthScaffold(
      showBack: !widget.updatePassword,
      children: [
        const SizedBox(height: 36),
        const PrayerEyebrow('Account access'),
        const SizedBox(height: 12),
        Text(
          widget.updatePassword
              ? 'Choose a new password'
              : 'Reset your password',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        Text(
          widget.updatePassword
              ? 'Use at least 8 characters.'
              : 'Enter your email to receive a password reset link.',
        ),
        const SizedBox(height: 28),
        Form(
          key: _form,
          child: Column(
            children: [
              if (!widget.updatePassword)
                TextFormField(
                  key: const Key('recovery-email'),
                  controller: _email,
                  enabled: !_auth.busy,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email address'),
                  validator: (value) => isValidEmail(value ?? '')
                      ? null
                      : 'Enter a valid email address.',
                )
              else ...[
                TextFormField(
                  key: const Key('recovery-password'),
                  controller: _password,
                  enabled: !_auth.busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: 'New password'),
                  validator: (value) => (value?.length ?? 0) >= 8
                      ? null
                      : 'Use at least 8 characters.',
                ),
                const SizedBox(height: 20),
                TextFormField(
                  key: const Key('recovery-confirmation'),
                  controller: _confirmation,
                  enabled: !_auth.busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Confirm new password',
                  ),
                  validator: (value) => value == _password.text
                      ? null
                      : 'The passwords do not match.',
                ),
              ],
            ],
          ),
        ),
        AuthFeedback(error: _auth.error, notice: _auth.notice),
        const SizedBox(height: 24),
        PrimaryAction(
          label: _auth.busy
              ? 'Please wait...'
              : widget.updatePassword
              ? 'Save password'
              : 'Send reset link',
          onPressed: _auth.busy ? null : _submit,
        ),
        if (widget.updatePassword)
          TextButton(
            onPressed: _auth.busy ? null : () => _auth.signOut(),
            child: const Text('Back to sign in'),
          ),
        const Spacer(),
      ],
    ),
  );
}
