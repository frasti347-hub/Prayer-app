import 'dart:async';

import 'package:flutter/material.dart';

import '../state/social_blocker_controller.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_components.dart';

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
      return Scaffold(
        appBar: AppBar(title: const Text('Social app blocker')),
        body: SafeArea(
          child: PrayerContent(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: Column(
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
                    const PrayerEyebrow('Choose apps'),
                    const SizedBox(height: 12),
                    _card([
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
                    ]),
                    if (controller.busy)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: LinearProgressIndicator(),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _card(List<Widget> children) => Material(
    color: PrayerColors.surface,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}
