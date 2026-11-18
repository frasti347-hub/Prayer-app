import 'package:flutter/material.dart';

import '../widgets/auth_components.dart';
import '../services/backend_services.dart';
import '../state/auth_controller.dart';
import 'email_signup_screen.dart';
import 'login_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  late final _auth = AuthController(service: BackendServices.auth);

  @override
  void dispose() {
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _auth,
    builder: (context, _) => AuthScaffold(
      children: [
        const SizedBox(height: 32),
        Text(
          'Assalamu alaikum',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 12),
        const Text(
          'Your next step toward a steady prayer routine.',
          textAlign: TextAlign.center,
        ),
        const Expanded(child: IllustrationSpace()),
        PrimaryAction(
          label: 'Continue with email',
          icon: Icons.mail_outline_rounded,
          onPressed: _auth.busy
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EmailSignupScreen(),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        GoogleAction(
          enabled: !_auth.busy,
          onPressed: _auth.googleAvailable ? () => _auth.google() : null,
        ),
        AuthFeedback(error: _auth.error, notice: _auth.notice),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Already have an account?'),
            TextButton(
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
              ),
              child: const Text('Log in'),
            ),
          ],
        ),
        const TermsNote(),
      ],
    ),
  );
}
