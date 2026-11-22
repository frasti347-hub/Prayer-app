import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/social_blocker_screen.dart';
import '../screens/permission_setup_screen.dart';
import '../services/permission_setup_service.dart';
import '../state/social_blocker_controller.dart';
import '../navigation/prayer_tab_route.dart';
import 'artwork_page.dart';
import 'social_blocker_disclosure.dart';

class SocialBlockerSettings extends StatefulWidget {
  const SocialBlockerSettings({super.key});
  @override
  State<SocialBlockerSettings> createState() => _SocialBlockerSettingsState();
}

class _SocialBlockerSettingsState extends State<SocialBlockerSettings> {
  late final AppLifecycleListener _lifecycle;
  final _controller = SocialBlockerController();
  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_controller.refresh()),
    );
    unawaited(_controller.refresh());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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
    if (!enabled) await _offerRelease();
  });

  /// Android lets the Accessibility service switch itself off, but only the
  /// user can remove Notification Access, so that page opens for them.
  Future<void> _offerRelease() async {
    final repository = _controller.repository;
    final status = await repository.read();
    if (!mounted || !(status.accessibility || status.audioAccess)) return;
    final held = [
      if (status.accessibility) 'Accessibility',
      if (status.audioAccess) 'Notification Access',
    ];
    if (!await showSocialBlockerRelease(context, held: held)) return;
    if (status.accessibility && !await repository.releaseAccessibility()) {
      await repository.openAccessibility();
      return;
    }
    if (status.audioAccess) await repository.openNotificationAccess();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => PageTile(
      key: const Key('social-blocker-settings'),
      icon: Icons.self_improvement,
      title: 'Social app blocker',
      subtitle:
          _controller.error ??
          _controller.status?.summary ??
          'Checking blocker...',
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
