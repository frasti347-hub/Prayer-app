import 'dart:async';

import 'package:flutter/material.dart';

import '../state/social_blocker_controller.dart';
import 'social_blocker_disclosure.dart';

class SocialBlockerPermissions extends StatefulWidget {
  const SocialBlockerPermissions({super.key});
  @override
  State<SocialBlockerPermissions> createState() =>
      _SocialBlockerPermissionsState();
}

class _SocialBlockerPermissionsState extends State<SocialBlockerPermissions>
    with WidgetsBindingObserver {
  final controller = SocialBlockerController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(controller.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(controller.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  Future<void> open(bool audio) => controller.update(() async {
    var status = await controller.repository.read();
    if (!mounted || (audio ? status.audioAccess : status.accessibility)) return;
    if (!await showSocialBlockerDisclosure(context, audio: audio) || !mounted) {
      return;
    }
    status = await controller.repository.read();
    if (!mounted || (audio ? status.audioAccess : status.accessibility)) return;
    await (audio
        ? controller.repository.openNotificationAccess()
        : controller.repository.openAccessibility());
  });

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => Column(
      children: [
        for (final audio in [false, true])
          ListTile(
            key: Key(
              audio
                  ? 'social-blocker-audio-access'
                  : 'social-blocker-accessibility',
            ),
            leading: Icon(
              audio ? Icons.volume_off_outlined : Icons.accessibility_new,
            ),
            title: Text(audio ? 'Audio pausing access' : 'Accessibility'),
            subtitle: Text(
              controller.error ??
                  (controller.status == null
                      ? 'Checking access...'
                      : (audio
                            ? controller.status!.audioAccess
                            : controller.status!.accessibility)
                      ? 'Allowed'
                      : 'Not allowed'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: controller.busy ? null : () => open(audio),
          ),
      ],
    ),
  );
}
