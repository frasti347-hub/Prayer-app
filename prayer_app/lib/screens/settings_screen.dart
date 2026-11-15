import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../services/device_settings_service.dart';
import '../data/prayer_calculation_settings.dart';
import '../services/prayer_schedule_service.dart';
import '../services/backend_services.dart';
import '../services/perf_trace.dart';
import '../state/settings_controller.dart';
import '../navigation/prayer_tab_route.dart';
import '../widgets/artwork_page.dart';
import '../data/legal_documents.dart';
import 'app_permissions_screen.dart';
import 'legal_screen.dart';
import 'heatmap_screen.dart';
import '../widgets/prayer_navigation_bar.dart';
import 'intro_screen.dart';
import 'alarm_test_screen.dart';
import '../services/prayer_alarm_service.dart';
import '../widgets/alarm_settings.dart';
import '../services/social_blocker_repository.dart';
import '../widgets/social_blocker_settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    this.controller,
    this.onOpenHome,
    this.onOpenGrid,
    super.key,
  });

  final SettingsController? controller;
  final VoidCallback? onOpenHome;
  final VoidCallback? onOpenGrid;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final AppLifecycleListener _lifecycle;
  // The last values read from the phone, shown at once when the tab reopens.
  static DeviceSettingsSnapshot? _lastSnapshot;
  static PrayerCalculationSettings? _lastCalculation;

  late final SettingsController _controller;

  @override
  void initState() {
    super.initState();
    final shared = widget.controller;
    final remembered = shared == null && _lastSnapshot != null;
    _controller =
        shared ??
        (SettingsController(
            scheduleService: PrayerScheduleService.instance,
            signOut: BackendServices.auth?.signOut,
            removeAccount: BackendServices.auth == null
                ? null
                : BackendServices.deleteAccount,
          )
          ..snapshot = _lastSnapshot ?? const DeviceSettingsSnapshot()
          ..calculationSettings = _lastCalculation
          ..addListener(_remember));
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_controller.refresh()),
    );
    PerfTrace.markDrawn(remembered ? 'settings_ready' : 'settings_first_frame');
    unawaited(
      _controller.refresh().whenComplete(
        () => PerfTrace.markDrawn('settings_ready'),
      ),
    );
  }

  void _remember() {
    _lastSnapshot = _controller.snapshot;
    _lastCalculation = _controller.calculationSettings;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _showError() {
    final error = _controller.errorMessage;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _open(DeviceSetting setting) async {
    final opened = await _controller.open(setting);
    if (mounted && !opened) _showError();
  }

  Future<void> _logOut() async {
    final completed = await _controller.logOut();
    if (!mounted) return;
    if (!completed) {
      _showError();
      return;
    }
    if (BackendServices.auth != null) return;
    // Remove private screens from the back stack without deleting prayer data
    // or the onboarding completion flag.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const IntroScreen()),
      (_) => false,
    );
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your account and the prayer history saved '
          'to it. Your alarms and settings stay on this phone. This can’t be '
          'undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('confirm-delete-account'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (!await _controller.deleteAccount()) {
      if (mounted) _showError();
      return;
    }
    // The sign-out that follows deletion sends the app back to the intro.
    messenger.showSnackBar(
      const SnackBar(content: Text('Your account was deleted.')),
    );
  }

  void _openLegal(LegalDocument document) => Navigator.of(
    context,
  ).push(PrayerTabRoute<void>(builder: (_) => LegalScreen(document: document)));

  void _about() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('About PrayerApp'),
      content: Text(
        'PrayerApp${_controller.snapshot.appVersion == null ? '' : '\nVersion ${_controller.snapshot.appVersion}'}',
      ),
      actions: [
        TextButton(
          onPressed: () =>
              showLicensePage(context: context, applicationName: 'PrayerApp'),
          child: const Text('Licenses'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => ArtworkPage(
      title: 'Settings',
      navigationBar: PrayerNavigationBar(
        activeTab: PrayerTab.settings,
        onHome: widget.onOpenHome ?? () => PrayerTabRoute.home(context),
        onGrid:
            widget.onOpenGrid ??
            () => PrayerTabRoute.open(context, (_) => const HeatmapScreen()),
        onSettings: () {},
      ),
      body: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_controller.scheduleService != null)
            _section('Prayer calculation', [
              PageTile(
                key: const Key('update-prayer-location'),
                icon: Icons.my_location_outlined,
                title: 'Use current location',
                subtitle:
                    _controller.calculationSettings?.timeZone ??
                    'Allow location access to calculate prayer times',
                trailing: _controller.isUpdatingSchedule
                    ? PageTile.busy
                    : const Icon(Icons.refresh),
                onTap: _controller.isUpdatingSchedule
                    ? null
                    : () async {
                        await _controller.updatePrayerLocation();
                        if (mounted) _showError();
                      },
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    DropdownButtonFormField<PrayerCalculationMethod>(
                      key: ValueKey(
                        'calculation-${_controller.calculationSettings?.method.name}-${_controller.scheduleRevision}',
                      ),
                      initialValue:
                          _controller.calculationSettings?.method ??
                          PrayerCalculationMethod.muslimWorldLeague,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Calculation method',
                      ),
                      items: [
                        for (final method in PrayerCalculationMethod.values)
                          DropdownMenuItem(
                            value: method,
                            child: Text(
                              method.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged:
                          _controller.isUpdatingSchedule ||
                              _controller.calculationSettings == null
                          ? null
                          : (method) async {
                              if (method == null) return;
                              await _controller.setCalculation(
                                method,
                                _controller.calculationSettings!.madhab,
                              );
                              if (mounted) _showError();
                            },
                    ),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<PrayerMadhab>(
                      key: ValueKey(
                        'madhab-${_controller.calculationSettings?.madhab.name}-${_controller.scheduleRevision}',
                      ),
                      initialValue:
                          _controller.calculationSettings?.madhab ??
                          PrayerMadhab.shafi,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Asr calculation',
                      ),
                      items: [
                        for (final madhab in PrayerMadhab.values)
                          DropdownMenuItem(
                            value: madhab,
                            child: Text(madhab.label),
                          ),
                      ],
                      onChanged:
                          _controller.isUpdatingSchedule ||
                              _controller.calculationSettings == null
                          ? null
                          : (madhab) async {
                              if (madhab == null) return;
                              await _controller.setCalculation(
                                _controller.calculationSettings!.method,
                                madhab,
                              );
                              if (mounted) _showError();
                            },
                    ),
                  ],
                ),
              ),
            ]),
          if (PrayerAlarmService.supported)
            AlarmSettings(onChanged: _controller.refresh),
          if (SocialBlockerRepository.supported)
            _section('Block apps', [
              const SocialBlockerSettings(),
            ], highlighted: true),
          _section('Prayer & alarms', [
            _setting(
              DeviceSetting.alarmVolume,
              Icons.volume_up_outlined,
              'Alarm volume',
              'Adjust the phone’s alarm volume',
            ),
            _setting(
              DeviceSetting.dateTime,
              Icons.schedule_outlined,
              'Date & time',
              'Manage automatic time and timezone',
            ),
          ]),
          _section('App', [
            PageTile(
              key: const Key('open-app-permissions'),
              icon: Icons.shield_outlined,
              title: 'App permissions',
              subtitle: _permissionsSummary(),
              onTap: () => Navigator.of(context).push(
                PrayerTabRoute<void>(
                  builder: (_) => AppPermissionsScreen(controller: _controller),
                ),
              ),
            ),
            if (kDebugMode)
              PageTile(
                key: const Key('open-alarm-test-tools'),
                icon: Icons.science_outlined,
                title: 'Alarm test tools',
                subtitle: 'Password required. Separate test history.',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AlarmTestScreen(),
                  ),
                ),
              ),
            PageTile(
              icon: Icons.info_outline,
              title: 'About',
              subtitle: _controller.snapshot.appVersion == null
                  ? null
                  : 'Version ${_controller.snapshot.appVersion}',
              onTap: _about,
            ),
            PageTile(
              key: const Key('open-terms'),
              icon: Icons.description_outlined,
              title: 'Terms and Conditions',
              onTap: () => _openLegal(termsAndConditions),
            ),
            PageTile(
              key: const Key('open-privacy'),
              icon: Icons.privacy_tip_outlined,
              title: 'Privacy Policy',
              onTap: () => _openLegal(privacyPolicy),
            ),
          ]),
          _section('Account', [
            PageTile(
              key: const Key('settings-logout'),
              icon: Icons.logout_outlined,
              title: 'Log out',
              trailing: _controller.isLoggingOut ? PageTile.busy : null,
              onTap: _controller.isLoggingOut ? null : _logOut,
            ),
            if (_controller.removeAccount != null)
              PageTile(
                key: const Key('settings-delete-account'),
                icon: Icons.delete_forever_outlined,
                title: 'Delete account',
                subtitle: 'Permanently delete your account and history',
                trailing: _controller.isDeletingAccount ? PageTile.busy : null,
                onTap: _controller.isDeletingAccount ? null : _deleteAccount,
              ),
          ]),
        ],
      ),
    ),
  );

  Widget _section(
    String title,
    List<Widget> rows, {
    bool highlighted = false,
  }) => PageSection(title: title, highlighted: highlighted, children: rows);

  Widget _setting(
    DeviceSetting setting,
    IconData icon,
    String title,
    String hint,
  ) {
    final status = _controller.snapshot.statuses[setting];
    return PageTile(
      key: Key('setting-${setting.name}'),
      icon: icon,
      title: title,
      subtitle: status == null ? hint : '$hint\n$status',
      onTap: () => _open(setting),
    );
  }

  String _permissionsSummary() {
    final missing = AppPermissionsScreen.missing(_controller.snapshot);
    return switch (missing) {
      0 => 'Location, alarms and app blocking access',
      1 => '1 permission is off',
      _ => '$missing permissions are off',
    };
  }
}
