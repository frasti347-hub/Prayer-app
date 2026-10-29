import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/social_blocker_screen.dart';
import '../state/social_blocker_controller.dart';
import '../theme/prayer_theme.dart';

class SocialBlockerSettings extends StatefulWidget {
  const SocialBlockerSettings({super.key});
  @override
  State<SocialBlockerSettings> createState() => _SocialBlockerSettingsState();
}

class _SocialBlockerSettingsState extends State<SocialBlockerSettings>
    with WidgetsBindingObserver {
  final _controller = SocialBlockerController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_controller.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => ListTile(
      key: const Key('social-blocker-settings'),
      leading: const Icon(Icons.self_improvement, color: PrayerColors.gold),
      title: const Text('Social app blocker'),
      subtitle: Text(
        _controller.error ??
            _controller.status?.summary ??
            'Checking blocker...',
      ),
      trailing: Switch(
        key: const Key('social-blocker-settings-switch'),
        value: _controller.status?.enabled ?? false,
        onChanged: _controller.busy || _controller.status == null
            ? null
            : (value) => _controller.update(
                () => _controller.repository.setEnabled(value),
              ),
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SocialBlockerScreen(controller: _controller),
        ),
      ),
    ),
  );
}
