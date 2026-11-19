import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/social_blocker_repository.dart';
import '../theme/home_palette.dart';
import '../widgets/artwork_page.dart';

/// Lists the phone's apps so one can be added to the blocker. Returns the
/// chosen app's package, or null when the user goes back.
class BlockedAppPickerScreen extends StatefulWidget {
  const BlockedAppPickerScreen({required this.repository, super.key});
  final SocialBlockerRepository repository;

  @override
  State<BlockedAppPickerScreen> createState() => _BlockedAppPickerScreenState();
}

class _BlockedAppPickerScreenState extends State<BlockedAppPickerScreen> {
  List<InstalledApp>? _apps;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final apps = await widget.repository.installedApps();
      if (mounted) setState(() => _apps = apps);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not list your apps.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final shown = [
      for (final app in _apps ?? <InstalledApp>[])
        if (query.isEmpty || app.name.toLowerCase().contains(query)) app,
    ];
    return ArtworkPage(
      title: 'Add apps',
      subtitle: 'Tap an app to block it at prayer time',
      showBack: true,
      body: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('social-app-search'),
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search apps',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 16),
          if (_error != null) ...[
            Text(_error!),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
          if (_apps == null && _error == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading apps',
                ),
              ),
            ),
          if (_apps != null && shown.isEmpty)
            PagePanel(
              child: Text(
                _apps!.isEmpty
                    ? 'Every app you can add is already in the list.'
                    : 'No apps match "${_query.trim()}".',
              ),
            ),
          for (final app in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _PickerRow(app),
            ),
        ],
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow(this.app);
  final InstalledApp app;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('social-pick-${app.package}'),
        onTap: () => Navigator.of(context).pop(app.package),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 11, 14, 11),
            child: Row(
              children: [
                AppIconTile(app.icon),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    app.name,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 17, fontWeight: FontWeight.w500),
                  ),
                ),
                Icon(Icons.add_rounded, color: palette.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An app's launcher icon in a 38 pixel rounded tile, or a plain tile when
/// the icon isn't available.
class AppIconTile extends StatelessWidget {
  const AppIconTile(this.bytes, {super.key});
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: 38,
        child: bytes == null
            ? ColoredBox(
                color: palette.track,
                child: Icon(
                  Icons.apps_rounded,
                  size: 22,
                  color: palette.secondary,
                ),
              )
            : Image.memory(
                bytes!,
                gaplessPlayback: true,
                excludeFromSemantics: true,
              ),
      ),
    );
  }
}
