import 'dart:async';

import 'package:flutter/material.dart';

import '../state/social_blocker_controller.dart';
import '../widgets/artwork_page.dart';

class SocialBlockerScreen extends StatefulWidget {
  const SocialBlockerScreen({required this.controller, super.key});
  final SocialBlockerController controller;
  @override
  State<SocialBlockerScreen> createState() => _SocialBlockerScreenState();
}

class _SocialBlockerScreenState extends State<SocialBlockerScreen>
    with WidgetsBindingObserver {
  SocialBlockerController get controller => widget.controller;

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final status = controller.status;
      return ArtworkPage(
        title: 'Social app blocker',
        subtitle: 'Choose the apps to pause at prayer time',
        showBack: true,
        body: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (status == null && controller.error == null)
              const LinearProgressIndicator(),
            if (controller.error != null) ...[
              Text(controller.error!),
              TextButton(
                onPressed: controller.busy ? null : controller.refresh,
                child: const Text('Retry'),
              ),
            ],
            if (status != null) ...[
              const PageSectionHeading(
                'Choose apps',
                padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
              ),
              PagePanel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final app in status.apps)
                      SwitchListTile(
                        key: Key('social-app-${app.package}'),
                        title: Text(app.name),
                        subtitle: Text(
                          app.installed ? 'Installed' : 'Not installed',
                        ),
                        value: app.enabled,
                        onChanged: controller.busy
                            ? null
                            : (value) => controller.update(
                                () => controller.repository.setApp(
                                  app.package,
                                  value,
                                ),
                              ),
                      ),
                  ],
                ),
              ),
              if (controller.busy)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(),
                ),
            ],
          ],
        ),
      );
    },
  );
}
