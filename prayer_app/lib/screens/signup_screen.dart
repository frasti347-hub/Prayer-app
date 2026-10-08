import 'package:flutter/material.dart';

import '../widgets/auth_components.dart';
import 'login_screen.dart';

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) => AuthScaffold(
    children: [
      const SizedBox(height: 48),
      Text(
        'Assalamu alaikum',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const Expanded(child: IllustrationSpace()),
      PrimaryAction(
        label: 'Continue with email',
        icon: Icons.mail_outline_rounded,
        onPressed: () {},
      ),
      const SizedBox(height: 12),
      const GoogleAction(),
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
  );
}
