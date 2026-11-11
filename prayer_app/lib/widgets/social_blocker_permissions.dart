import 'dart:async';

import 'package:flutter/material.dart';

import '../state/social_blocker_controller.dart';
import 'artwork_page.dart';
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

  String _status(bool audio) {
    final status = controller.status;
    if (controller.error != null) return controller.error!;
    if (status == null) return 'Checking access...';
    return (audio ? status.audioAccess : status.accessibility)
        ? 'Allowed'
        : 'Not allowed';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => PageSection(
      title: 'Social app blocker',
      children: [
        for (final audio in [false, true])
          PageTile(
            key: Key(
              audio
                  ? 'social-blocker-audio-access'
                  : 'social-blocker-accessibility',
            ),
            icon: audio ? Icons.volume_off_outlined : Icons.accessibility_new,
            iconActive: _status(audio) == 'Allowed',
            title: audio ? 'Audio pausing access' : 'Accessibility',
            subtitle: _status(audio),
            onTap: controller.busy ? null : () => open(audio),
          ),
      ],
    ),
  );
}
