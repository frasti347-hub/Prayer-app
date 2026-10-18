import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/home_artwork_settings.dart';
import '../data/prayer_values.dart';
import '../state/home_controller.dart';
import '../services/prayer_schedule_service.dart';
import '../services/prayer_location_service.dart';
import '../theme/prayer_response_colors.dart';
import '../theme/prayer_theme.dart';
import '../widgets/prayer_navigation_bar.dart';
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
    with WidgetsBindingObserver {
  late final HomeController _controller;
  Timer? _refreshTimer;

  void _openGrid() {
    final openGrid = widget.onOpenGrid;
    if (openGrid != null) {
      openGrid();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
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
    navigator
        .push(
          MaterialPageRoute<void>(
            builder: (_) => SettingsScreen(
              onOpenHome: () =>
                  navigator.popUntil((route) => route == homeRoute),
              onOpenGrid: () {
                navigator.popUntil((route) => route == homeRoute);
                _openGrid();
              },
            ),
          ),
        )
        .then((_) {
          if (mounted) unawaited(_controller.refresh(updateLocation: true));
        });
  }

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        HomeController(scheduleService: PrayerScheduleService.instance);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_controller.refresh(updateLocation: true));
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(_controller.refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.refresh(updateLocation: true));
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemStatusBarContrastEnforced: false,
      ),
      child: Scaffold(
        bottomSheet: _controller.scheduleError == null
            ? (_controller.isLoading &&
                      _controller.today.every(
                        (prayer) => prayer.effectiveTime == null,
                      )
                  ? const SafeArea(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: Icon(Icons.location_searching, size: 20),
                            ),
                            SizedBox(width: 16),
                            Expanded(
                              child: Text('Calculating prayer times...'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : null)
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _controller.scheduleError is PrayerLocationException
                              ? (_controller.scheduleError
                                        as PrayerLocationException)
                                    .message
                              : 'Could not update prayer times. Please try again.',
                        ),
                      ),
                      TextButton(
                        onPressed: _openSettings,
                        child: const Text('Settings'),
                      ),
                    ],
                  ),
                ),
              ),
        body: LayoutBuilder(
          builder: (context, bodyConstraints) {
            final topInset = MediaQuery.paddingOf(context).top;
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final contentHeight = math.max(
              bodyConstraints.maxHeight - topInset,
              650 * scale,
            );
            final artwork =
                widget.skyAssetForTime?.call(_controller.now) ??
                _controller.artwork.asset;
            final artworkLayout = HomeArtworkSettings.forAsset(artwork);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (topInset > 0)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: topInset,
                    child: _StatusBarSky(
                      asset: artwork,
                      artworkHeight: contentHeight * .41 + 24,
                      layout: artworkLayout,
                    ),
                  ),
                SafeArea(
                  bottom: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final scale =
                          MediaQuery.textScalerOf(context).scale(16) / 16;
                      final height = math.max(
                        constraints.maxHeight,
                        650 * scale,
                      );
                      final next = _controller.nextPrayer;
                      return SingleChildScrollView(
                        child: SizedBox(
                          height: height,
                          child: Stack(
                            children: [
                              Column(
                                children: [
                                  SizedBox(
                                    height: height * .41,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        ClipPath(
                                          clipper: const _HeroImageClipper(),
                                          child: _HomeArtworkImage(
                                            asset: artwork,
                                            imageKey: const Key('home-artwork'),
                                            width: constraints.maxWidth,
                                            height: height * .41 + 24,
                                            layout: artworkLayout,
                                          ),
                                        ),
                                        Column(
                                          children: [
                                            const SizedBox(height: 20),
                                            Text(
                                              next?.name.storedValue ?? '',
                                              key: const Key(
                                                'next-prayer-name',
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .headlineLarge,
                                              textAlign: TextAlign.center,
                                            ),
                                            Text(
                                              _time(next?.effectiveTime),
                                              key: const Key(
                                                'next-prayer-time',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 22,
                                              ),
                                            ),
                                            const Spacer(),
                                          ],
                                        ),
                                        const Positioned(
                                          left: 0,
                                          right: 0,
                                          bottom: 0,
                                          height: _CurvePainter.dividerHeight,
                                          child: _CurvedDivider(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    // Keep room for the full-size circles, their arc and arrow.
                                    height: math.max(128.0, height * .16),
                                    child: Column(
                                      children: [
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 25,
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                for (
                                                  var i = 0;
                                                  i < _controller.today.length;
                                                  i++
                                                )
                                                  Padding(
                                                    padding: EdgeInsets.only(
                                                      top: (i - 2).abs() * 10,
                                                    ),
                                                    child: _PrayerCircle(
                                                      prayer:
                                                          _controller.today[i],
                                                      now: _controller.now,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        Transform.translate(
                                          offset: const Offset(0, -8),
                                          child: SizedBox(
                                            key: const Key('home-grid-arrow'),
                                            width: 80,
                                            height: 48,
                                            child: Center(
                                              child: Semantics(
                                                label: 'Prayer grid',
                                                child: const SizedBox(
                                                  width: 64,
                                                  height: 14,
                                                  child: CustomPaint(
                                                    painter:
                                                        _GridArrowPainter(),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Transform.translate(
                                          offset: const Offset(
                                            0,
                                            -_CurvePainter.lowerLift,
                                          ),
                                          child: const SizedBox(
                                            height: _CurvePainter.dividerHeight,
                                            child: _CurvedDivider(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        32,
                                        0,
                                        32,
                                        14,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            "Today's prayers",
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(fontSize: 24),
                                          ),
                                          const SizedBox(height: 8),
                                          for (final prayer
                                              in _controller.today)
                                            Expanded(
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 7,
                                                ),
                                                child: _PrayerTimeButton(
                                                  key: Key(
                                                    'prayer-time-button-${prayer.name.name}',
                                                  ),
                                                  prayer: prayer.name,
                                                  time: _time(
                                                    prayer.displayedAlarmTime,
                                                  ),
                                                  onPressed: () => widget
                                                      .onEditPrayerTime
                                                      ?.call(prayer.name),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Positioned(
                                top: height * .41 - _CurvePainter.dividerHeight,
                                left: 0,
                                right: 0,
                                height:
                                    math.max(128.0, height * .16) +
                                    _CurvePainter.dividerHeight,
                                child: ClipPath(
                                  clipper: const _GridRegionClipper(),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: InkWell(
                                      key: const Key('home-grid-region'),
                                      highlightColor: PrayerColors.gold
                                          .withValues(alpha: .10),
                                      splashFactory: NoSplash.splashFactory,
                                      onTap: _openGrid,
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
        bottomNavigationBar: PrayerNavigationBar(
          activeTab: PrayerTab.home,
          onHome: () {},
          onGrid: _openGrid,
          onSettings: _openSettings,
        ),
      ),
    ),
  );

  static String _time(DateTime? time) {
    if (time == null) return '';
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    return '$hour:${time.minute.toString().padLeft(2, '0')}';
  }
}

class _PrayerTimeButton extends StatelessWidget {
  const _PrayerTimeButton({
    required this.prayer,
    required this.time,
    required this.onPressed,
    super.key,
  });

  final PrayerName prayer;
  final String time;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: PrayerColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: PrayerColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    prayer.storedValue,
                    style: const TextStyle(
                      fontSize: 16,
                      color: PrayerColors.text,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                time,
                key: Key('alarm-time-${prayer.name}'),
                style: const TextStyle(
                  fontSize: 16,
                  color: PrayerColors.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _HomeArtworkImage extends StatelessWidget {
  const _HomeArtworkImage({
    required this.asset,
    required this.width,
    required this.height,
    required this.layout,
    this.imageKey,
  });

  final String asset;
  final double width;
  final double height;
  final HomeArtworkLayout layout;
  final Key? imageKey;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, layout.verticalOffset),
    child: OverflowBox(
      alignment: Alignment.topCenter,
      minHeight: height,
      maxHeight: height,
      child: Transform.scale(
        scale: layout.scale,
        alignment: Alignment.topCenter,
        child: Image.asset(
          asset,
          key: imageKey,
          width: width,
          height: height,
          fit: BoxFit.cover,
          alignment: Alignment.bottomCenter,
          excludeFromSemantics: true,
        ),
      ),
    ),
  );
}

class _StatusBarSky extends StatelessWidget {
  const _StatusBarSky({
    required this.asset,
    required this.artworkHeight,
    required this.layout,
  });

  final String asset;
  final double artworkHeight;
  final HomeArtworkLayout layout;

  @override
  Widget build(BuildContext context) => ClipRect(
    // Reflect only the visible top sky strip so the seam matches the hero,
    // without resizing or repositioning the illustration below the status bar.
    child: Transform.flip(
      flipY: true,
      child: _HomeArtworkImage(
        asset: asset,
        width: MediaQuery.sizeOf(context).width,
        height: artworkHeight,
        layout: layout,
      ),
    ),
  );
}

class _PrayerCircle extends StatelessWidget {
  const _PrayerCircle({required this.prayer, required this.now});
  final HomePrayer prayer;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final color = PrayerResponseColors.forBucket(prayer.bucketAt(now));
    return Semantics(
      label: prayer.name.storedValue,
      child: Container(
        key: Key('prayer-circle-${prayer.name.name}'),
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(
            color: color ?? PrayerColors.secondary,
            width: 1.5,
          ),
        ),
        child: Text(
          prayer.name.storedValue[0],
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: color == null ? PrayerColors.text : PrayerColors.background,
          ),
        ),
      ),
    );
  }
}

class _GridArrowPainter extends CustomPainter {
  const _GridArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = PrayerColors.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final end = Offset(size.width - 1, size.height * .6);
    canvas.drawPath(
      Path()
        ..moveTo(1, end.dy)
        ..quadraticBezierTo(size.width / 2, end.dy - 4, end.dx, end.dy),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(end.dx - 5, end.dy - 4)
        ..lineTo(end.dx, end.dy)
        ..lineTo(end.dx - 6, end.dy + 3),
      stroke,
    );
  }

  @override
  bool shouldRepaint(_GridArrowPainter oldDelegate) => false;
}

class _CurvedDivider extends StatelessWidget {
  const _CurvedDivider();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(child: CustomPaint(painter: _CurvePainter()));
}

class _HeroImageClipper extends CustomClipper<Path> {
  const _HeroImageClipper();

  @override
  Path getClip(Size size) {
    final origin = size.height - _CurvePainter.dividerHeight;
    final edge = size.height - _CurvePainter.inset;
    final control =
        origin - _CurvePainter.dividerHeight + 3 * _CurvePainter.inset;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, edge)
      ..quadraticBezierTo(size.width / 2, control, 0, edge)
      ..close();
  }

  @override
  bool shouldReclip(_HeroImageClipper oldClipper) => false;
}

class _GridRegionClipper extends CustomClipper<Path> {
  const _GridRegionClipper();

  @override
  Path getClip(Size size) {
    // Follow the exact divider paths, including the lower divider's translation.
    const topEdge = _CurvePainter.dividerHeight;
    const topControl = -_CurvePainter.dividerHeight + 4 * _CurvePainter.inset;
    const bottomEdge = _CurvePainter.dividerHeight - 2 * _CurvePainter.inset;
    const bottomControl =
        -_CurvePainter.dividerHeight + 2 * _CurvePainter.inset;
    final bottomOrigin =
        size.height - _CurvePainter.dividerHeight - _CurvePainter.lowerLift;
    return Path()
      ..moveTo(0, topEdge)
      ..quadraticBezierTo(size.width / 2, topControl, size.width, topEdge)
      ..lineTo(size.width, bottomOrigin + bottomEdge)
      ..quadraticBezierTo(
        size.width / 2,
        bottomOrigin + bottomControl,
        0,
        bottomOrigin + bottomEdge,
      )
      ..close();
  }

  @override
  bool shouldReclip(_GridRegionClipper oldClipper) => false;
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter();

  static const dividerHeight = 18.0;
  static const lowerLift = 8.0;
  static const inset = 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    // Keep the crest's stroke and antialiasing inside the painting bounds.
    final curve = Path()
      ..moveTo(0, size.height - inset)
      ..quadraticBezierTo(
        size.width / 2,
        -size.height + 3 * inset,
        size.width,
        size.height - inset,
      );
    canvas.drawPath(
      curve,
      Paint()
        ..color = PrayerColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_CurvePainter oldDelegate) => false;
}
