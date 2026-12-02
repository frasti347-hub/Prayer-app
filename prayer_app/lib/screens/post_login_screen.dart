import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/prayer_values.dart';
import '../data/sky_cycle.dart';
import '../navigation/prayer_tab_route.dart';
import '../widgets/artwork_page.dart';
import '../widgets/prayer_sky_hero.dart';
import '../state/home_controller.dart';
import '../services/prayer_schedule_service.dart';
import '../services/prayer_location_service.dart';
import '../theme/prayer_theme.dart';
import '../theme/home_palette.dart';
import '../theme/prayer_response_colors.dart';
import '../config/home_artwork_settings.dart';
import '../state/page_artwork.dart';
import '../widgets/prayer_navigation_bar.dart';
import '../widgets/prayer_components.dart';
import '../widgets/alarm_access_notice.dart';
import '../widgets/history_upload_notice.dart';
import '../services/prayer_alarm_service.dart';
import '../services/app_route_observer.dart';
import '../services/backend_services.dart';
import '../services/app_clock.dart';
import '../services/perf_trace.dart';
import 'heatmap_screen.dart';
import 'settings_screen.dart';

class PostLoginScreen extends StatefulWidget {
  const PostLoginScreen({
    this.controller,
    this.skyAssetForTime,
    this.onOpenGrid,
    this.onOpenSettings,
    this.onEditPrayerTime,
    this.fixAlarmAccess,
    super.key,
  });

  final HomeController? controller;
  // The supplied sky assets and their time boundaries can be connected here.
  final String? Function(DateTime)? skyAssetForTime;
  final VoidCallback? onOpenGrid;
  final VoidCallback? onOpenSettings;
  final ValueChanged<PrayerName>? onEditPrayerTime;

  /// Replaces the Android prompt or settings page in tests.
  final AlarmAccessFix? fixAlarmAccess;

  @override
  State<PostLoginScreen> createState() => _PostLoginScreenState();
}

class _PostLoginScreenState extends State<PostLoginScreen> with RouteAware {
  late final AppLifecycleListener _lifecycle;
  late final HomeController _controller;
  Timer? _refreshTimer;
  Timer? _clockTimer;
  ModalRoute<dynamic>? _route;
  bool _tracedTimes = false;
  final ScrollController _scroll = ScrollController();

  /// Once another tab fully covers Home, Home goes back to the top, so it
  /// returns the way every other tab opens and its artwork lines up with the
  /// tab it comes back from.
  void _scrollToTopWhenCovered(AnimationStatus status) {
    if (status == AnimationStatus.completed && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void _openGrid() {
    final openGrid = widget.onOpenGrid;
    if (openGrid != null) {
      openGrid();
      return;
    }
    PrayerTabRoute.open(
      context,
      (_) => HeatmapScreen(onOpenSettings: widget.onOpenSettings),
    );
  }

  void _openSettings() {
    if (widget.onOpenSettings != null) {
      widget.onOpenSettings!();
      return;
    }
    PrayerTabRoute.open(context, (_) => const SettingsScreen());
  }

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        HomeController(
          scheduleService: PrayerScheduleService.instance,
          loadAlarmPreferences: PrayerAlarmService.instance.preferences,
          loadAlarmStatus: PrayerAlarmService.instance.status,
          saveAlarmPreference: PrayerAlarmService.supported
              ? PrayerAlarmService.instance.savePrayerAlarm
              : null,
        );
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _controller.tick();
        // Access first, so a slow location refresh never delays the notice.
        unawaited(_controller.recheckAlarmAccess());
        unawaited(_controller.refresh(updateLocation: true));
      },
    );
    PerfTrace.mark('home_mounted');
    unawaited(BackendServices.historyPages?.warm(AppClock.instance.now()));
    unawaited(
      _controller
          .refresh(updateLocation: true)
          .whenComplete(() => PerfTrace.mark('home_idle')),
    );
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
    final previous = _route;
    if (previous != null) {
      PageArtwork.leavingOf(previous)
          .removeStatusListener(_scrollToTopWhenCovered);
    }
    _route = route;
    if (route != null) {
      appRouteObserver.subscribe(this, route);
      PageArtwork.leavingOf(route).addStatusListener(_scrollToTopWhenCovered);
    }
  }

  @override
  void didPopNext() {
    PerfTrace.markDrawn('home_resumed');
    if (!mounted) return;
    unawaited(_controller.recheckAlarmAccess());
    unawaited(_controller.refresh());
  }

  Future<void> _toggleAlarm(PrayerName prayer) async {
    try {
      await _controller.toggleAlarm(prayer);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save this alarm. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _clockTimer?.cancel();
    _lifecycle.dispose();
    appRouteObserver.unsubscribe(this);
    final route = _route;
    if (route != null) {
      PageArtwork.leavingOf(route)
          .removeStatusListener(_scrollToTopWhenCovered);
    }
    _scroll.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      if (PerfTrace.enabled &&
          !_tracedTimes &&
          _controller.today.any((prayer) => prayer.effectiveTime != null)) {
        _tracedTimes = true;
        PerfTrace.markDrawn('home_times');
      }
      final asset = HomeArtworkSettings.selectAsset(
        widget.skyAssetForTime?.call(_controller.now) ??
            _controller.artwork.asset,
      );
      final palette = HomePalette.forAsset(asset);
      PageArtwork.publish(asset);
      return Theme(
        data: palette.theme(Theme.of(context)),
        child: Builder(
          builder: (context) => _buildHome(context, asset, palette),
        ),
      );
    },
  );

  Widget _buildHome(BuildContext context, String asset, HomePalette palette) =>
      AnnotatedRegion<SystemUiOverlayStyle>(
        value: palette.systemOverlayStyle,
        child: Scaffold(
          body: SafeArea(
            top: false,
            bottom: false,
            child: SingleChildScrollView(
              controller: _scroll,
              child: _HomeLayout(
                hero: PrayerSkyHero(
                  now: _controller.now,
                  prayer: _controller.nextPrayer,
                  previousPrayerAt: _controller.previousPrayerAt,
                  asset: asset,
                  cycle: SkyCycle.at(
                    _controller.now,
                    daylight: _controller.daylight,
                  ),
                ),
                content: PrayerContent(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_controller.blockedAlarmAccess.isNotEmpty)
                          AlarmAccessNotice(
                            missing: _controller.blockedAlarmAccess,
                            fix: widget.fixAlarmAccess,
                            onFixed: _controller.recheckAlarmAccess,
                          ),
                        if (PrayerAlarmService.supported)
                          HistoryUploadNotice(onUploaded: _controller.refresh),
                        if (_controller.scheduleError != null ||
                            _controller.loadError != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: PrayerPanel(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.location_off_outlined,
                                    color: palette.accent,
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
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_searching,
                                  size: 18,
                                  color: palette.accent,
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text('Calculating prayer times...'),
                                ),
                              ],
                            ),
                          ),
                        _TodayHeading(
                          progress: _controller.todayProgress,
                          onOpenHistory: _openGrid,
                        ),
                        const SizedBox(height: 6),
                        for (final prayer in _controller.today) ...[
                          _PrayerRow(
                            key: Key('prayer-time-button-${prayer.name.name}'),
                            prayer: prayer,
                            now: _controller.now,
                            isNext: identical(prayer, _controller.nextPrayer),
                            alarmEnabled: _controller.alarmEnabled(prayer.name),
                            alarmSaving: _controller.alarmSaving(prayer.name),
                            onToggleAlarm:
                                _controller.canToggleAlarm(prayer.name)
                                ? () => _toggleAlarm(prayer.name)
                                : null,
                            onPressed: widget.onEditPrayerTime == null
                                ? null
                                : () => widget.onEditPrayerTime!(prayer.name),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  ),
                ),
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

class _HomeLayout extends StatelessWidget {
  const _HomeLayout({required this.hero, required this.content});
  final Widget hero;
  final Widget content;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 700) {
        // The list starts over the hero's faded ground, below the Kaaba.
        final heroHeight = PrayerSkyHero.heightFor(
          context,
          constraints.maxWidth,
        );
        return Stack(
          children: [
            hero,
            Padding(
              padding: EdgeInsets.only(
                top: heroHeight - PrayerSkyHero.listOverlap,
              ),
              child: PageMotion(child: content),
            ),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: hero),
          Expanded(
            flex: 6,
            child: Padding(
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + 28,
              ),
              child: content,
            ),
          ),
        ],
      );
    },
  );
}

/// "Today" with a link to the history page that also gives today's tally.
class _TodayHeading extends StatelessWidget {
  const _TodayHeading({required this.progress, required this.onOpenHistory});
  final DailyPrayerProgress progress;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final text = Theme.of(context).textTheme;
    final tallyColor = progress.occurred == 0
        ? palette.accent
        : PrayerResponseColors.forUncompleted(
            progress.occurred - progress.completed,
          );
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Semantics(
              header: true,
              child: Text(
                'Today',
                key: const Key('home-today-heading'),
                style: text.titleLarge?.copyWith(color: palette.text),
              ),
            ),
          ),
        ),
        Flexible(
          fit: FlexFit.tight,
          child: Align(
            alignment: Alignment.centerRight,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: const Key('home-grid-region'),
                onTap: onOpenHistory,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12, right: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            '${progress.completed} of 5 prayed',
                            style: text.labelMedium?.copyWith(
                              color: tallyColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          key: const Key('home-grid-arrow'),
                          size: 20,
                          color: tallyColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String _status(HomePrayer prayer, DateTime now) => switch (prayer.status) {
  PrayerStatus.confirmed => 'Prayed',
  PrayerStatus.missed =>
    prayer.responseBucket == ResponseBucket.alarmOff
        ? 'Alarm not set'
        : 'Missed',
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
    required this.alarmEnabled,
    required this.alarmSaving,
    this.onToggleAlarm,
    this.onPressed,
    super.key,
  });
  final HomePrayer prayer;
  final DateTime now;
  final bool isNext;
  final bool alarmEnabled;
  final bool alarmSaving;
  final VoidCallback? onToggleAlarm;
  final VoidCallback? onPressed;

  static const _prayedInk = Color(0xFF2E7D52);
  static const _prayedFill = Color(0xFFD8F0E2);

  /// Scheduled prayers need no chip: the time already says it.
  Widget? _chip(HomePalette palette) {
    if (!alarmEnabled) {
      return _StatusChip(
        label: 'Alarm off',
        ink: palette.secondary,
        fill: palette.track.withValues(alpha: .18),
      );
    }
    final status = _status(prayer, now);
    if (isNext) {
      return _StatusChip(
        label: 'Next',
        ink: HomePalette.earthYellow,
        fill: HomePalette.earthYellow.withValues(alpha: .18),
      );
    }
    return switch (prayer.status) {
      PrayerStatus.confirmed => const _StatusChip(
        label: 'Prayed',
        icon: Icons.check_rounded,
        ink: _prayedInk,
        fill: _prayedFill,
      ),
      // Unknown, not a failure: answered later in History.
      PrayerStatus.missed
          when prayer.responseBucket == ResponseBucket.alarmOff =>
        _StatusChip(
          label: status,
          ink: palette.secondary,
          fill: palette.track.withValues(alpha: .18),
        ),
      PrayerStatus.missed => _StatusChip(
        label: status,
        ink: palette.error,
        fill: palette.error.withValues(alpha: .12),
      ),
      PrayerStatus.firing => _StatusChip(
        label: status,
        ink: palette.accent,
        fill: palette.accent.withValues(alpha: .14),
      ),
      PrayerStatus.pending when status != 'Scheduled' => _StatusChip(
        label: status,
        ink: palette.secondary,
        fill: palette.track.withValues(alpha: .18),
      ),
      PrayerStatus.pending => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final foreground = isNext ? HomePalette.selectedText : palette.text;
    final secondary = isNext
        ? HomePalette.highlight.secondary
        : palette.secondary;
    final icon = switch (prayer.name) {
      PrayerName.fajr => Icons.wb_twilight_outlined,
      PrayerName.dhuhr => Icons.wb_sunny_outlined,
      PrayerName.asr => Icons.light_mode_outlined,
      PrayerName.maghrib => Icons.wb_twilight_outlined,
      PrayerName.isha => Icons.nightlight_outlined,
    };
    final time = prayer.displayedAlarmTime;
    final chip = _chip(palette);
    return Material(
      color: isNext ? palette.selected : palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Large text stacks the time under the name instead of
              // squeezing both onto one line.
              final scaled = MediaQuery.textScalerOf(context).scale(16);
              final stacked =
                  constraints.maxWidth < 280 ||
                  (scaled > 22 && constraints.maxWidth < scaled * 16);
              final name = Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color:
                            (isNext ? HomePalette.earthYellow : palette.accent)
                                .withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        icon,
                        size: 18,
                        color: isNext
                            ? HomePalette.earthYellow
                            : palette.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    // The chip drops under the name when text is enlarged.
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          prayer.name.storedValue,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: foreground,
                          ),
                        ),
                        ?chip,
                      ],
                    ),
                  ),
                ],
              );
              final value = Text.rich(
                TextSpan(
                  text: clockTime(time),
                  children: [
                    TextSpan(
                      text: ' ${clockPeriod(time)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: secondary,
                      ),
                    ),
                  ],
                ),
                style: TextStyle(
                  fontSize: 17,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                  fontFeatures: PrayerFonts.tabular,
                ),
              );
              final details = stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, const SizedBox(height: 10), value],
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
              return Row(
                children: [
                  Expanded(child: details),
                  const SizedBox(width: 8),
                  Semantics(
                    toggled: alarmEnabled,
                    child: IconButton(
                      key: Key('prayer-mute-${prayer.name.name}'),
                      tooltip:
                          '${alarmEnabled ? 'Mute' : 'Unmute'} ${prayer.name.storedValue} alarm',
                      onPressed: onToggleAlarm,
                      color: foreground,
                      disabledColor: secondary,
                      icon: alarmSaving
                          ? SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: foreground,
                              ),
                            )
                          : Icon(
                              alarmEnabled
                                  ? Icons.volume_up_outlined
                                  : Icons.volume_off_outlined,
                            ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.ink,
    required this.fill,
    this.icon,
  });
  final String label;
  final Color ink;
  final Color fill;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          ExcludeSemantics(child: Icon(icon, size: 13, color: ink)),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
          ),
        ),
      ],
    ),
  );
}
