import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/social_blocker_screen.dart';
import '../screens/permission_setup_screen.dart';
import '../services/permission_setup_service.dart';
import '../state/social_blocker_controller.dart';
import '../navigation/prayer_tab_route.dart';
import 'artwork_page.dart';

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

  Future<void> _setEnabled(bool enabled) => _controller.update(() async {
    if (enabled) {
      var status = await _controller.repository.read();
      if (!mounted) return;
      if (!status.accessibility || !status.audioAccess) {
        final completed = await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (routeContext) => PermissionSetupScreen(
              scope: PermissionScope.blocker,
              autoComplete: true,
              service: AndroidPermissionSetupService(
                socialBlocker: _controller.repository,
                blockerOnly: true,
              ),
              onCompleted: () async => Navigator.of(routeContext).pop(true),
              onDeferred: () async => Navigator.of(routeContext).pop(false),
            ),
          ),
        );
        if (!mounted || completed != true) return;
        status = await _controller.repository.read();
      }
      if (!status.accessibility || !status.audioAccess) return;
    }
    await _controller.repository.setEnabled(enabled);
  });

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => ListTile(
      key: const Key('social-blocker-settings'),
      leading: const PageIconTile(Icons.self_improvement),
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
            : _setEnabled,
      ),
      onTap: () => Navigator.of(context).push(
        PrayerTabRoute<void>(
          builder: (_) => SocialBlockerScreen(controller: _controller),
        ),
      ),
    ),
  );
}
