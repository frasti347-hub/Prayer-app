import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/social_blocker_repository.dart';
import '../state/social_blocker_controller.dart';
import '../theme/home_palette.dart';
import '../widgets/artwork_page.dart';
import '../widgets/prayer_switch.dart';
import 'blocked_app_picker_screen.dart';

class SocialBlockerScreen extends StatefulWidget {
  const SocialBlockerScreen({required this.controller, super.key});
  final SocialBlockerController controller;
  @override
  State<SocialBlockerScreen> createState() => _SocialBlockerScreenState();
}

class _SocialBlockerScreenState extends State<SocialBlockerScreen> {
  late final AppLifecycleListener _lifecycle;
  SocialBlockerController get controller => widget.controller;

  /// Switches show the new value at once and slide back if the save fails.
  final _pending = <String, bool>{};
  final _icons = <String, Uint8List>{};
  Set<String> _iconsFor = const {};

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(controller.refresh()),
    );
    controller.addListener(_syncIcons);
    unawaited(controller.refresh());
    _syncIcons();
  }

  @override
  void dispose() {
    controller.removeListener(_syncIcons);
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _syncIcons() async {
    final wanted = {
      for (final app in controller.status?.apps ?? <SocialBlockerApp>[])
        if (app.installed) app.package,
    };
    if (setEquals(wanted, _iconsFor)) return;
    _iconsFor = wanted;
    final missing = wanted.difference(_icons.keys.toSet()).toList();
    if (missing.isEmpty) return;
    try {
      final icons = await controller.repository.icons(missing);
      if (mounted) setState(() => _icons.addAll(icons));
    } catch (_) {
      // Rows fall back to a plain tile until the next status change retries.
      _iconsFor = const {};
    }
  }

  Future<void> _setApp(SocialBlockerApp app, bool value) async {
    if (controller.busy) return;
    setState(() => _pending[app.package] = value);
    await controller.update(
      () => controller.repository.setApp(app.package, value),
    );
    if (mounted) setState(() => _pending.remove(app.package));
  }

  Future<void> _addApps() async {
    final package = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) =>
            BlockedAppPickerScreen(repository: controller.repository),
      ),
    );
    if (package == null || !mounted) return;
    await controller.update(() => controller.repository.addApp(package));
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
              for (final app in status.apps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: BlockerAppRow(
                    key: Key('social-app-${app.package}'),
                    app: app,
                    icon: _icons[app.package],
                    value: _pending[app.package] ?? app.enabled,
                    onChanged: controller.busy
                        ? null
                        : (value) => _setApp(app, value),
                    onRemove: !app.custom || controller.busy
                        ? null
                        : () => controller.update(
                            () => controller.repository.removeApp(app.package),
                          ),
                  ),
                ),
              PagePanel(
                padding: EdgeInsets.zero,
                radius: 20,
                child: PageTile(
                  key: const Key('social-add-apps'),
                  icon: Icons.add_rounded,
                  title: 'Add apps',
                  subtitle: 'Block any other app on this phone',
                  onTap: controller.busy ? null : _addApps,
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

/// One app in the blocker, laid out like the website's alarm rows: an icon
/// tile, the name and whether it is installed, and the website's switch. The
/// icon and text fade to grey while the app is not blocked.
class BlockerAppRow extends StatelessWidget {
  const BlockerAppRow({
    required this.app,
    required this.value,
    required this.onChanged,
    this.icon,
    this.onRemove,
    super.key,
  });

  final SocialBlockerApp app;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Uint8List? icon;

  /// Shown for apps the user added.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 11, 14, 11),
            child: Row(
              children: [
                Expanded(
                  child: SwitchedOffFade(
                    off: !value,
                    child: Row(
                      children: [
                        AppIconTile(icon),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                app.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium?.copyWith(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w500,
                                  height: 1.3,
                                ),
                              ),
                              Text(
                                app.installed ? 'Installed' : 'Not installed',
                                style: text.bodyMedium?.copyWith(
                                  fontSize: 14,
                                  height: 1.3,
                                  color: palette.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (app.custom)
                  IconButton(
                    key: Key('social-remove-${app.package}'),
                    tooltip: 'Remove ${app.name}',
                    color: palette.secondary,
                    onPressed: onRemove,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                PrayerSwitch(
                  key: Key('social-switch-${app.package}'),
                  value: value,
                  onChanged: onChanged,
                  semanticLabel: 'Block ${app.name}',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
