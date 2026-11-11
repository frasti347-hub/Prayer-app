import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'intro_screen.dart';
import 'onboarding_screen.dart';
import 'permission_setup_screen.dart';

/// Checks local completion before displaying either opening flow.
class LaunchScreen extends StatefulWidget {
  const LaunchScreen({
    this.nextScreen = const IntroScreen(),
    this.completed,
    this.permissionsGranted = false,
    super.key,
  });
  final Widget nextScreen;

  /// Startup results read before the first frame, which then needs no spinner.
  final bool? completed;
  final bool permissionsGranted;

  static const _completionKey = 'onboarding_completed';

  static Future<bool> loadCompletion() async =>
      await SharedPreferencesAsync().getBool(_completionKey) ?? false;

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen> {
  static const _completionKey = LaunchScreen._completionKey;
  final _preferences = SharedPreferencesAsync();
  late Future<bool> _completion;

  @override
  void initState() {
    super.initState();
    final completed = widget.completed;
    _completion = completed == null
        ? _loadCompletion()
        : Future.value(completed);
  }

  Future<bool> _loadCompletion() => LaunchScreen.loadCompletion();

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
    initialData: widget.completed,
    builder: (context, snapshot) {
      if (snapshot.data == true) {
        return PermissionGate(
          granted: widget.permissionsGranted,
          child: widget.nextScreen,
        );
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
      if (snapshot.data == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return OnboardingScreen(onCompleted: _finishIntroduction);
    },
  );
}
