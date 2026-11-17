import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../services/backend_services.dart';
import '../state/auth_controller.dart';
import '../widgets/auth_components.dart';
import '../widgets/prayer_components.dart';

class EmailSignupScreen extends StatefulWidget {
  const EmailSignupScreen({this.controller, super.key});
  final AuthController? controller;
  @override
  State<EmailSignupScreen> createState() => _EmailSignupScreenState();
}

class _EmailSignupScreenState extends State<EmailSignupScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  late final AuthController _auth;
  bool _hidePassword = true;
  bool _agreedToTerms = false;
  bool _showTermsError = false;

  @override
  void initState() {
    super.initState();
    _auth = widget.controller ?? AuthController(service: BackendServices.auth);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    if (widget.controller == null) _auth.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_auth.busy) return;
    final formValid = _form.currentState!.validate();
    setState(() => _showTermsError = !_agreedToTerms);
    if (!formValid || !_agreedToTerms) return;
    FocusScope.of(context).unfocus();
    final success = await _auth.signUp(_email.text, _password.text);
    if (success && mounted) {
      TextInput.finishAutofillContext();
      _password.clear();
      _confirmation.clear();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _auth,
    builder: (context, _) => AuthScaffold(
      children: [
        const SizedBox(height: 36),
        const PrayerEyebrow('Begin with intention'),
        const SizedBox(height: 12),
        Text(
          'Create your account',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 12),
        const Text('Save your prayer history and access it after signing in.'),
        const SizedBox(height: 28),
        Form(
          key: _form,
          child: AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('signup-email'),
                  controller: _email,
                  enabled: !_auth.busy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email address'),
                  validator: (value) => isValidEmail(value ?? '')
                      ? null
                      : 'Enter a valid email address.',
                ),
                const SizedBox(height: 20),
                TextFormField(
                  key: const Key('signup-password'),
                  controller: _password,
                  enabled: !_auth.busy,
                  obscureText: _hidePassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: 'At least 8 characters',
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
                      ),
                    ),
                  ),
                  validator: (value) => (value?.length ?? 0) >= 8
                      ? null
                      : 'Use at least 8 characters.',
                ),
                const SizedBox(height: 20),
                TextFormField(
                  key: const Key('signup-confirmation'),
                  controller: _confirmation,
                  enabled: !_auth.busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                  ),
                  validator: (value) => value == _password.text
                      ? null
                      : 'The passwords do not match.',
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Checkbox(
                      key: const Key('signup-agreement'),
                      value: _agreedToTerms,
                      semanticLabel: 'Agree to the Terms and Conditions and Privacy Policy',
                      onChanged: _auth.busy
                          ? null
                          : (value) => setState(() {
                              _agreedToTerms = value ?? false;
                              if (_agreedToTerms) _showTermsError = false;
                            }),
                    ),
                    const Expanded(child: TermsNote()),
                  ],
                ),
                if (_showTermsError)
                  Text(
                    'You need to check this box.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                AuthFeedback(error: _auth.error, notice: _auth.notice),
                const SizedBox(height: 24),
                PrimaryAction(
                  label: _auth.busy ? 'Creating account...' : 'Create account',
                  onPressed: _auth.busy ? null : _submit,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Spacer(),
      ],
    ),
  );
}
