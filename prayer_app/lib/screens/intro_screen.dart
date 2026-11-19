import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../config/supabase_config.dart';
import '../services/backend_services.dart';
import '../state/auth_controller.dart';
import '../theme/prayer_theme.dart';
import '../widgets/auth_components.dart';
import 'login_screen.dart';
import 'signup_screen.dart';
import 'alarm_test_screen.dart';

class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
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
      showBack: false,
      children: [
        const SizedBox(height: 36),
        Text.rich(
          const TextSpan(
            children: [
              TextSpan(text: 'The way to your\n'),
              TextSpan(
                text: '5 daily prayers',
                style: TextStyle(color: PrayerColors.gold),
              ),
            ],
          ),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const Expanded(child: IllustrationSpace()),
        const SizedBox(height: 24),
        if (SupabaseConfig.emailSignIn) ...[
          PrimaryAction(
            label: 'Sign up',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SignupScreen()),
            ),
          ),
          const SizedBox(height: 12),
        ] else
          PrimaryAction(
            label: _auth.busy ? 'Signing in...' : 'Continue with Google',
            onPressed: _auth.busy
                ? null
                : _auth.googleAvailable
                ? _auth.google
                : () => showAuthUnavailable(context, 'Google sign-in'),
          ),
        if (kDebugMode)
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AlarmTestScreen()),
            ),
            child: const Text('Alarm test tools'),
          ),
        if (SupabaseConfig.emailSignIn)
          OutlinedButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
            ),
            child: const Text('Log in'),
          )
        else ...[
          AuthFeedback(error: _auth.error, notice: _auth.notice),
          const TermsNote(),
        ],
        const SizedBox(height: 8),
      ],
    ),
  );
}
