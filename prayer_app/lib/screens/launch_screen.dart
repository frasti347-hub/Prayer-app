import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'intro_screen.dart';
import 'onboarding_screen.dart';
import 'permission_setup_screen.dart';
import '../services/permission_setup_service.dart';

/// Checks local completion before displaying either opening flow.
class LaunchScreen extends StatefulWidget {
  const LaunchScreen({this.nextScreen = const IntroScreen(), super.key});
  final Widget nextScreen;

  @override
  State<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<LaunchScreen> {
  static const _completionKey = 'onboarding_completed';
  static const _permissionKey = 'permission_setup_completed';
  final _preferences = SharedPreferencesAsync();
  bool _permissionsCompleted = false;
  late Future<bool> _completion;

  @override
  void initState() {
    super.initState();
    _completion = _loadCompletion();
  }

  Future<bool> _loadCompletion() async {
    _permissionsCompleted = await _preferences.getBool(_permissionKey) ?? false;
    return await _preferences.getBool(_completionKey) ?? false;
  }

  Future<void> _finishIntroduction() async {
    await _preferences.setBool(_completionKey, true);
    if (!mounted) return;
    if (!AndroidPermissionSetupService().supported || _permissionsCompleted) {
      await _finishPermissions(context);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (context) => PermissionSetupScreen(
          onCompleted: () => _finishPermissions(context),
        ),
      ),
      (_) => false,
    );
  }

  Future<void> _finishPermissions(BuildContext completionContext) async {
    await _preferences.setBool(_permissionKey, true);
    if (!completionContext.mounted) return;
    Navigator.of(completionContext).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => widget.nextScreen),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _completion,
    builder: (context, snapshot) {
      if (snapshot.data == true) {
        if (_permissionsCompleted ||
            !AndroidPermissionSetupService().supported) {
          return widget.nextScreen;
        }
        return PermissionSetupScreen(
          onCompleted: () => _finishPermissions(context),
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
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return OnboardingScreen(onCompleted: _finishIntroduction);
    },
  );
}
