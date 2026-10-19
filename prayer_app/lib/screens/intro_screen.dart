import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../theme/prayer_theme.dart';
import '../widgets/auth_components.dart';
import 'login_screen.dart';
import 'signup_screen.dart';
import 'alarm_test_screen.dart';

class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key});

  @override
  Widget build(BuildContext context) => AuthScaffold(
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
      const Text(
        'Build a little more intention into every day.',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      PrimaryAction(
        label: 'Sign up',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const SignupScreen()),
        ),
      ),
      const SizedBox(height: 12),
      if (kDebugMode)
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AlarmTestScreen()),
          ),
          child: const Text('Alarm test tools'),
        ),
      OutlinedButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        ),
        child: const Text('Log in'),
      ),
      const SizedBox(height: 26),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 4,
            height: 4,
            decoration: const BoxDecoration(
              color: PrayerColors.gold,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              'Small steps. Steady faith.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
    ],
  );
}
