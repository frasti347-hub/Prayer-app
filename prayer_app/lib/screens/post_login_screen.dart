import 'dart:async';

import 'package:flutter/material.dart';

import '../data/prayer_values.dart';
import '../data/sky_cycle.dart';
import '../navigation/prayer_tab_route.dart';
import '../widgets/prayer_sky_hero.dart';
import '../state/home_controller.dart';
import '../services/prayer_schedule_service.dart';
import '../services/prayer_location_service.dart';
import '../theme/prayer_response_colors.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_navigation_bar.dart';
import '../widgets/prayer_components.dart';
import '../widgets/history_upload_notice.dart';
import '../services/prayer_alarm_service.dart';
import '../services/app_route_observer.dart';
import '../services/backend_services.dart';
import '../services/app_clock.dart';
import 'heatmap_screen.dart';
import 'settings_screen.dart';

class PostLoginScreen extends StatefulWidget {
  const PostLoginScreen({
    this.controller,
    this.skyAssetForTime,
    this.onOpenGrid,
    this.onOpenSettings,
    this.onEditPrayerTime,
    super.key,
  });

  final HomeController? controller;
  // The supplied sky assets and their time boundaries can be connected here.
  final String? Function(DateTime)? skyAssetForTime;
  final VoidCallback? onOpenGrid;
  final VoidCallback? onOpenSettings;
  final ValueChanged<PrayerName>? onEditPrayerTime;

  @override
  State<PostLoginScreen> createState() => _PostLoginScreenState();
}

class _PostLoginScreenState extends State<PostLoginScreen>
    with WidgetsBindingObserver, RouteAware {
  late final HomeController _controller;
  Timer? _refreshTimer;
  Timer? _clockTimer;
  ModalRoute<dynamic>? _route;

  void _openGrid() {
    final openGrid = widget.onOpenGrid;
    if (openGrid != null) {
      openGrid();
      return;
    }
    Navigator.of(context).push(
      PrayerTabRoute<void>(
        builder: (_) => HeatmapScreen(onOpenSettings: widget.onOpenSettings),
      ),
    );
  }

  void _openSettings() {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    final navigator = Navigator.of(context);
    final homeRoute = ModalRoute.of(context)!;
    navigator.push(
      PrayerTabRoute<void>(
        builder: (_) => SettingsScreen(
          onOpenHome: () => navigator.popUntil((route) => route == homeRoute),
          onOpenGrid: () {
            navigator.popUntil((route) => route == homeRoute);
            _openGrid();
          },
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        HomeController(
          scheduleService: PrayerScheduleService.instance,
          loadAlarmPreferences: PrayerAlarmService.instance.preferences,
        );
    WidgetsBinding.instance.addObserver(this);
    unawaited(BackendServices.historyPages?.warm(AppClock.instance.now()));
    unawaited(_controller.refresh(updateLocation: true));
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(_controller.refresh());
    });
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _controller.tick();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    appRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) appRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    if (mounted) unawaited(_controller.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.tick();
      unawaited(_controller.refresh(updateLocation: true));
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    appRouteObserver.unsubscribe(this);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => Scaffold(
      body: SafeArea(
        top: false,
        bottom: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrayerSkyHero(
                now: _controller.now,
                prayer: _controller.nextPrayer,
                asset:
                    widget.skyAssetForTime?.call(_controller.now) ??
                    _controller.artwork.asset,
                cycle: SkyCycle.at(
                  _controller.now,
                  daylight: _controller.daylight,
                ),
              ),
              PrayerContent(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (PrayerAlarmService.supported)
                        HistoryUploadNotice(onUploaded: _controller.refresh),
                      if (_controller.scheduleError != null ||
                          _controller.loadError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: PrayerPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.location_off_outlined,
                                  color: PrayerColors.gold,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _controller.scheduleError
                                          is PrayerLocationException
                                      ? (_controller.scheduleError
                                                as PrayerLocationException)
                                            .message
                                      : 'Could not update prayer times. Please try again.',
                                ),
                                TextButton(
                                  onPressed: _openSettings,
                                  child: const Text('Open settings'),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (_controller.isLoading &&
                          !_controller.today.any(
                            (prayer) => prayer.effectiveTime != null,
                          ))
                        const Padding(
                          padding: EdgeInsets.only(top: 16),
                          child: Row(
                            children: [
                              Icon(
                                Icons.location_searching,
                                size: 18,
                                color: PrayerColors.gold,
                              ),
                              SizedBox(width: 12),
                              Expanded(
                                child: Text('Calculating prayer times...'),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 20),
                      Material(
                        color: PrayerColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const Key('home-grid-region'),
                          onTap: _openGrid,
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${_controller.today.where((p) => p.status == PrayerStatus.confirmed).length} of 5 prayers completed',
                                        style: const TextStyle(
                                          color: PrayerColors.text,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          for (final prayer
                                              in _controller.today)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: 8,
                                              ),
                                              child: Semantics(
                                                label:
                                                    '${prayer.name.storedValue}, ${_status(prayer, _controller.now)}',
                                                child: Container(
                                                  key: Key(
                                                    'prayer-circle-${prayer.name.name}',
                                                  ),
                                                  width: 24,
                                                  height: 6,
                                                  decoration: BoxDecoration(
                                                    color:
                                                        PrayerResponseColors.forBucket(
                                                          prayer.bucketAt(
                                                            _controller.now,
                                                          ),
                                                        ) ??
                                                        PrayerColors.border,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          3,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  key: Key('home-grid-arrow'),
                                  color: PrayerColors.gold,
                                  size: 22,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Text(
                        "Today's prayers",
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 18),
                      for (final prayer in _controller.today) ...[
                        _PrayerRow(
                          key: Key('prayer-time-button-${prayer.name.name}'),
                          prayer: prayer,
                          now: _controller.now,
                          isNext: identical(prayer, _controller.nextPrayer),
                          onPressed: widget.onEditPrayerTime == null
                              ? null
                              : () => widget.onEditPrayerTime!(prayer.name),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: PrayerNavigationBar(
        activeTab: PrayerTab.home,
        onHome: () {},
        onGrid: _openGrid,
        onSettings: _openSettings,
      ),
    ),
  );
}

String _time(DateTime? time) => time == null
    ? '--:--'
    : '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')}';
String _period(DateTime? time) => time == null
    ? ''
    : time.hour < 12
    ? 'AM'
    : 'PM';
String _status(HomePrayer prayer, DateTime now) => switch (prayer.status) {
  PrayerStatus.confirmed => 'Prayed',
  PrayerStatus.missed => 'Missed',
  PrayerStatus.firing => 'Time to pray',
  PrayerStatus.pending =>
    prayer.displayedAlarmTime == null
        ? 'Time not set'
        : prayer.displayedAlarmTime!.isBefore(now)
        ? 'Not recorded'
        : 'Scheduled',
};

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.prayer,
    required this.now,
    required this.isNext,
    this.onPressed,
    super.key,
  });
  final HomePrayer prayer;
  final DateTime now;
  final bool isNext;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final foreground = isNext ? PrayerColors.background : PrayerColors.text;
    final secondary = isNext ? PrayerColors.background : PrayerColors.secondary;
    final icon = switch (prayer.name) {
      PrayerName.fajr => Icons.wb_twilight_outlined,
      PrayerName.dhuhr => Icons.wb_sunny_outlined,
      PrayerName.asr => Icons.light_mode_outlined,
      PrayerName.maghrib => Icons.wb_twilight_outlined,
      PrayerName.isha => Icons.nightlight_outlined,
    };
    final time = prayer.displayedAlarmTime;
    return Material(
      color: isNext ? PrayerColors.green : PrayerColors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stacked =
                  constraints.maxWidth < 320 &&
                  MediaQuery.textScalerOf(context).scale(16) > 22;
              final name = Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      size: 22,
                      color: isNext ? foreground : PrayerColors.gold,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          prayer.name.storedValue,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: foreground,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isNext ? 'Up next' : _status(prayer, now),
                          style: TextStyle(fontSize: 12, color: secondary),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final value = Text(
                '${_time(time)} ${_period(time)}',
                style: TextStyle(
                  fontSize: 20,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -.5,
                  color: foreground,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );
              return stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, const SizedBox(height: 14), value],
                    )
                  : Row(
                      children: [
                        Expanded(child: name),
                        const SizedBox(width: 12),
                        value,
                        if (onPressed != null) ...[
                          const SizedBox(width: 8),
                          Icon(Icons.edit_outlined, size: 16, color: secondary),
                        ],
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}
