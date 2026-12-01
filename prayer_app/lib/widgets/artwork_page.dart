import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/home_artwork_settings.dart';
import '../navigation/tab_motion.dart';
import '../services/perf_trace.dart';
import '../state/page_artwork.dart';
import '../theme/home_palette.dart';
import 'prayer_components.dart';

const heroTextShadow = [Shadow(color: Color(0x40000000), blurRadius: 12)];

/// The Kaaba artwork, fading into the ground colour at its lower edge.
class ArtworkImage extends StatelessWidget {
  const ArtworkImage({required this.asset, super.key});
  final String asset;

  @override
  Widget build(BuildContext context) {
    final layout = HomeArtworkSettings.forAsset(asset);
    return ExcludeSemantics(
      child: ClipRect(
        child: Transform.translate(
          offset: Offset(0, -layout.moveUp),
          child: Transform.scale(
            scale: layout.scale,
            alignment: Alignment.bottomCenter,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) {
                final imageSide = math.max(bounds.width, bounds.height);
                final groundHeight = imageSide * .14;
                final fadeHeight = HomeArtworkSettings.bottomFadeHeight.clamp(
                  0.0,
                  math.min(groundHeight, bounds.height),
                );
                final fadeStart = bounds.height > 0
                    ? 1 - fadeHeight / bounds.height
                    : 1.0;
                final fadeSpan = 1 - fadeStart;
                return LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white,
                    Colors.white.withValues(alpha: .84375),
                    Colors.white.withValues(alpha: .5),
                    Colors.white.withValues(alpha: .15625),
                    fadeHeight > 0 ? Colors.transparent : Colors.white,
                  ],
                  stops: [
                    fadeStart,
                    fadeStart + fadeSpan * .25,
                    fadeStart + fadeSpan * .5,
                    fadeStart + fadeSpan * .75,
                    1.0,
                  ],
                ).createShader(bounds);
              },
              child: Image.asset(
                asset,
                key: const Key('home-artwork'),
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
                gaplessPlayback: true,
                frameBuilder: PerfTrace.enabled
                    ? (context, child, frame, _) {
                        if (frame != null) PerfTrace.markDrawn('home_artwork');
                        return child;
                      }
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The artwork filling its box, which may run taller while a tab switch
/// resizes it to the other page's height.
class SharedArtwork extends StatelessWidget {
  const SharedArtwork({required this.asset, super.key});
  final String asset;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final route = ModalRoute.of(context);
      final own = constraints.maxHeight;
      if (route == null) return ArtworkImage(asset: asset);
      PageArtwork.setHeight(route, own);
      PageArtwork.setScroll(route, Scrollable.maybeOf(context)?.position);
      return AnimatedBuilder(
        animation: Listenable.merge([
          route.animation,
          PageArtwork.leavingOf(route),
        ]),
        builder: (context, child) => OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: SizedBox(
            height: PageArtwork.heightDuringSwitch(
              route,
              own,
              reduceMotion: MediaQuery.disableAnimationsOf(context),
            ),
            width: constraints.maxWidth,
            child: child,
          ),
        ),
        child: ArtworkImage(asset: asset),
      );
    },
  );
}

/// A page's text and boxes during a tab switch, on [TabMotion]'s timeline:
/// the leaving page's fade out and drop first, the arriving page's fade in
/// and rise into place a beat later.
class PageMotion extends StatelessWidget {
  const PageMotion({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route == null) return child;
    return AnimatedBuilder(
      animation: Listenable.merge([
        route.animation,
        PageArtwork.leavingOf(route),
      ]),
      builder: (context, child) {
        final change = PageArtwork.switchOf(route);
        final still = MediaQuery.disableAnimationsOf(context);
        var offset = 0.0;
        var opacity = 1.0;
        if (change != null) {
          final t = change.progress;
          // The tab route on top fades as a whole, artwork included.
          if (!change.onTop) opacity = PageArtwork.shown(change);
          if (!still) {
            offset =
                TabMotion.drop *
                (change.arriving
                    ? 1 - TabMotion.rise.transform(t)
                    : TabMotion.leave.transform(t));
          }
        }
        // Always the same two wrappers, so the page's state survives a switch.
        return Opacity(
          opacity: opacity,
          child: Transform.translate(offset: Offset(0, offset), child: child),
        );
      },
      child: child,
    );
  }
}

/// The artwork and its shade on a page under a tab switch. They stay whole
/// while both pages draw the artwork in one place, and fade with the page's
/// text when this page is scrolled and its artwork sits elsewhere.
class ArtworkFade extends StatelessWidget {
  const ArtworkFade({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route == null) return child;
    return AnimatedBuilder(
      animation: Listenable.merge([
        route.animation,
        PageArtwork.leavingOf(route),
      ]),
      builder: (context, child) =>
          Opacity(opacity: PageArtwork.artworkOpacity(route), child: child),
      child: child,
    );
  }
}

/// Darkens the top of the sky so white text and status icons stay readable.
class ArtworkShade extends StatelessWidget {
  const ArtworkShade({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF0A1428).withValues(alpha: .34),
            const Color(0xFF0A1428).withValues(alpha: .08),
            Colors.transparent,
          ],
          stops: const [0, .45, .62],
        ),
      ),
    ),
  );
}

/// A round, see-through button that sits on the sky.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 21),
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: .2),
      foregroundColor: HomePalette.heroText,
      disabledBackgroundColor: Colors.white.withValues(alpha: .1),
      disabledForegroundColor: HomePalette.heroText.withValues(alpha: .5),
      minimumSize: const Size(44, 44),
    ),
  );
}

/// A page laid out like Home: a band of the time-of-day artwork with the
/// title on the sky, fading into the ground, which stays as the page colour.
class ArtworkPage extends StatelessWidget {
  const ArtworkPage({
    required this.body,
    this.title,
    this.subtitle,
    this.header,
    this.trailing,
    this.showBack = false,
    this.navigationBar,
    this.bottomBar,
    this.onRefresh,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 32),
    super.key,
  });

  /// Built inside the page theme, so [HomePalette.of] works in it.
  final WidgetBuilder body;
  final String? title;
  final String? subtitle;

  /// Replaces the title and subtitle on the sky.
  final Widget? header;
  final Widget? trailing;
  final bool showBack;
  final Widget? navigationBar;
  final Widget? bottomBar;
  final RefreshCallback? onRefresh;
  final EdgeInsetsGeometry padding;

  double _headerHeight(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final titleHeight = title == null && header == null
        ? 0.0
        : math.max(scale.scale(30) * 1.15, 44.0);
    final subtitleHeight = subtitle == null ? 0.0 : 4 + scale.scale(13) * 1.35;
    return 12 + titleHeight + subtitleHeight;
  }

  /// Tall enough that the Kaaba sits below the title.
  double _bandHeight(BuildContext context, double width) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + _headerHeight(context);
    final natural = top + 14 + .44 * math.min(width, 600);
    return natural
        .clamp(top + 60, math.max(top + 60, media.size.height * .42))
        .toDouble();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: PageArtwork.current,
    builder: (context, asset, _) {
      final palette = HomePalette.forAsset(asset);
      return Theme(
        data: palette.theme(Theme.of(context)),
        child: Builder(builder: (context) => _page(context, asset, palette)),
      );
    },
  );

  Widget _page(BuildContext context, String asset, HomePalette palette) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.systemOverlayStyle.copyWith(
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: palette.background,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final band = _bandHeight(context, constraints.maxWidth);
            final headerBottom = top + _headerHeight(context);
            final overlap = math.min(
              .15 * math.min(constraints.maxWidth, 600),
              math.max(0.0, band - headerBottom - 8),
            );
            Widget scroll = SingleChildScrollView(
              physics: onRefresh == null
                  ? null
                  : const AlwaysScrollableScrollPhysics(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    height: band,
                    width: double.infinity,
                    child: ArtworkFade(
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.none,
                        children: [
                          SharedArtwork(asset: asset),
                          const ArtworkShade(),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        showBack ? 12 : 22,
                        top + 12,
                        14,
                        0,
                      ),
                      child: PageMotion(child: _sky(context)),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: band - overlap),
                    child: PageMotion(
                      child: PrayerContent(
                        child: Padding(padding: padding, child: body(context)),
                      ),
                    ),
                  ),
                ],
              ),
            );
            if (onRefresh != null) {
              scroll = RefreshIndicator(
                onRefresh: onRefresh!,
                edgeOffset: top,
                child: scroll,
              );
            }
            return scroll;
          },
        ),
        bottomNavigationBar: bottomBar ?? navigationBar,
      ),
    );
  }

  Widget _sky(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final heading =
        header ??
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Semantics(
                header: true,
                child: Text(
                  title!,
                  key: const Key('page-title'),
                  style: text.headlineLarge?.copyWith(
                    color: HomePalette.heroText,
                    shadows: heroTextShadow,
                  ),
                ),
              ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: text.labelMedium?.copyWith(
                  color: HomePalette.heroText.withValues(alpha: .92),
                  shadows: heroTextShadow,
                ),
              ),
            ],
          ],
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack) ...[
          GlassIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(child: heading),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

/// A box on an artwork page. [highlighted] fills it with Delft Blue and
/// switches its contents to cream and Earth Yellow. No borders either way.
class PagePanel extends StatelessWidget {
  const PagePanel({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.highlighted = false,
    this.radius = 22,
    super.key,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.maybeOf(context);
    final theme = Theme.of(context);
    final inner = highlighted ? HomePalette.highlight.theme(theme) : theme;
    return Material(
      color: highlighted
          ? HomePalette.highlight.background
          : palette?.surface ?? theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: inner,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: inner.colorScheme.onSurface),
          child: IconTheme.merge(
            data: IconThemeData(color: inner.colorScheme.onSurfaceVariant),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// A titled box of rows on an artwork page, with a line between rows.
class PageSection extends StatelessWidget {
  const PageSection({
    required this.title,
    required this.children,
    this.highlighted = false,
    super.key,
  });
  final String title;
  final List<Widget> children;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageSectionHeading(title),
        PagePanel(
          padding: EdgeInsets.zero,
          highlighted: highlighted,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                children[i],
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// A row in a [PageSection]: an icon tile, a title and an optional detail.
/// Rows that open something show a chevron unless given another [trailing].
class PageTile extends StatelessWidget {
  const PageTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconActive = true,
    super.key,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool iconActive;

  /// The spinner a row shows in place of its chevron while it works.
  static const busy = SizedBox.square(
    dimension: 20,
    child: CircularProgressIndicator(strokeWidth: 2),
  );

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
    leading: PageIconTile(icon, active: iconActive),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing:
        trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right)),
    onTap: onTap,
  );
}

/// A section title on an artwork page.
class PageSectionHeading extends StatelessWidget {
  const PageSectionHeading(
    this.title, {
    this.detail,
    this.padding = const EdgeInsets.fromLTRB(4, 18, 4, 10),
    super.key,
  });
  final String title;
  final String? detail;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.maybeOf(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: text.titleLarge?.copyWith(color: palette?.accent),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 2),
            Text(detail!, style: text.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// A rounded tile holding a row's icon.
class PageIconTile extends StatelessWidget {
  const PageIconTile(
    this.icon, {
    this.size = 36,
    this.active = true,
    super.key,
  });
  final IconData icon;
  final double size;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.maybeOf(context) ?? HomePalette.highlight;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: active ? palette.accent.withValues(alpha: .13) : palette.track,
          borderRadius: BorderRadius.circular(size / 3),
        ),
        child: Icon(
          icon,
          size: size / 2,
          color: active ? palette.accent : palette.secondary,
        ),
      ),
    );
  }
}
