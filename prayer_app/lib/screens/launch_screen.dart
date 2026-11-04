import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'intro_screen.dart';
import 'onboarding_screen.dart';
import 'permission_setup_screen.dart';

/// Checks local completion before displaying either opening flow.
class LaunchScreen extends StatefulWidget {
  const LaunchScreen({this.nextScreen = const IntroScreen(), super.key});
  final Widget nextScreen;

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen> {
  static const _completionKey = 'onboarding_completed';
  final _preferences = SharedPreferencesAsync();
  late Future<bool> _completion;

  @override
  void initState() {
    super.initState();
    _completion = _loadCompletion();
  }

  Future<bool> _loadCompletion() async {
    return await _preferences.getBool(_completionKey) ?? false;
  }

  Future<void> _finishIntroduction() async {
    await _preferences.setBool(_completionKey, true);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => PermissionGate(child: widget.nextScreen),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _completion,
    builder: (context, snapshot) {
      if (snapshot.data == true) {
        return PermissionGate(child: widget.nextScreen);
      }
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => setState(() => _completion = _loadCompletion()),
              child: const Text('Unable to open the app. Tap to retry.'),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return OnboardingScreen(onCompleted: _finishIntroduction);
    },
  );
}
