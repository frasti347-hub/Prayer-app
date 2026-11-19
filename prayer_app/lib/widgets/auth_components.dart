import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../data/legal_documents.dart';
import '../screens/legal_screen.dart';
import '../theme/prayer_theme.dart';
import 'prayer_components.dart';

/// A scrollable phone layout that also stays readable with a keyboard or large text.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    required this.children,
    this.showBack = true,
    this.showHeader = true,
    super.key,
  });

  final List<Widget> children;
  final bool showBack;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PrayerColors.background,
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 340,
            child: _SunsetBand(),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: math.max(0, constraints.maxHeight - 40),
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (showHeader) _AuthHeader(showBack: showBack),
                                ...children,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Delft Blue through Taupe and Persian Orange to Earth Yellow, fading out.
class _SunsetBand extends StatelessWidget {
  const _SunsetBand();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Opacity(
      opacity: .55,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Colors.transparent],
          stops: [.55, 1],
        ).createShader(bounds),
        child: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF353B56),
                Color(0xFF7D7585),
                Color(0xFFC99379),
                Color(0xFFFBB45E),
                Color(0x00FBB45E),
              ],
              stops: [0, .38, .66, .84, 1],
            ),
          ),
        ),
      ),
    ),
  );
}

class _AuthHeader extends StatelessWidget {
  const _AuthHeader({required this.showBack});
  final bool showBack;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (showBack)
        IconButton.outlined(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
          style: IconButton.styleFrom(
            side: const BorderSide(color: PrayerColors.outline),
          ),
        ),
      if (showBack) const Spacer(),
      const PrayerBrand(),
      if (!showBack) const Spacer(),
    ],
  );
}

/// Reuses the app's own artwork inside an architectural arch.
class IllustrationSpace extends StatelessWidget {
  const IllustrationSpace({
    this.asset = 'Images/kaaba_palms-night.png',
    super.key,
  });
  final String asset;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Container(
          width: 280,
          height: 240,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            border: Border.all(color: PrayerColors.gold.withValues(alpha: .35)),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(150),
              bottom: Radius.circular(20),
            ),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(144),
              bottom: Radius.circular(15),
            ),
            child: Image.asset(
              asset,
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
            ),
          ),
        ),
      ),
    ),
  );
}

class PrimaryAction extends StatelessWidget {
  const PrimaryAction({
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    super.key,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(child: Text(label, textAlign: TextAlign.center)),
        const SizedBox(width: 12),
        Icon(icon, size: 19),
      ],
    ),
  );
}

class GoogleAction extends StatelessWidget {
  const GoogleAction({this.onPressed, this.enabled = true, super.key});
  final VoidCallback? onPressed;
  final bool enabled;

  // Google's Sign in with Google branding fixes these colours, the G mark,
  // Roboto Medium and the label, so they don't come from the app theme.
  // https://developers.google.com/identity/branding-guidelines
  static const _fill = Color(0xFF131314);
  static const _stroke = Color(0xFF8E918F);
  static const _label = Color(0xFFE3E3E3);

  @override
  Widget build(BuildContext context) {
    final active = enabled;
    return OutlinedButton(
      onPressed: active
          ? onPressed ?? () => showAuthUnavailable(context, 'Google sign-in')
          : null,
      style: OutlinedButton.styleFrom(
        backgroundColor: _fill,
        foregroundColor: _label,
        disabledBackgroundColor: _fill.withValues(alpha: .38),
        disabledForegroundColor: _label.withValues(alpha: .38),
        side: BorderSide(
          color: active ? _stroke : _stroke.withValues(alpha: .12),
        ),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w500,
          fontSize: 14,
          height: 20 / 14,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Opacity(
            opacity: active ? 1 : .38,
            child: SvgPicture.asset(
              'Images/google_g.svg',
              width: 20,
              height: 20,
              excludeFromSemantics: true,
            ),
          ),
          const SizedBox(width: 10),
          const Flexible(
            child: Text('Continue with Google', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class AuthDivider extends StatelessWidget {
  const AuthDivider({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 22),
    child: Row(
      children: [
        Expanded(child: Divider(color: PrayerColors.border)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'or',
            style: TextStyle(color: PrayerColors.secondary, fontSize: 12),
          ),
        ),
        Expanded(child: Divider(color: PrayerColors.border)),
      ],
    ),
  );
}

class TermsNote extends StatelessWidget {
  const TermsNote({super.key, this.textAlign = TextAlign.left});

  /// Centered under a full width sign in button, left beside a checkbox.
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    Widget link(String label, LegalDocument document, String key) => TextButton(
      key: Key(key),
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: small,
      ),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LegalScreen(document: document),
        ),
      ),
      child: Text(label),
    );
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: 'By signing up, you agree to our '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: link(
              'Terms and Conditions',
              termsAndConditions,
              'signup-terms',
            ),
          ),
          const TextSpan(text: ' and '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: link('Privacy Policy', privacyPolicy, 'signup-privacy'),
          ),
        ],
      ),
      style: small,
      textAlign: textAlign,
    );
  }
}

/// This UI phase must never imply an account was created or a reset email sent.
Future<void> showAuthUnavailable(
  BuildContext context,
  String action,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    backgroundColor: PrayerColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    title: Text('$action is coming soon'),
    // A debug build without .env reaches this too. Say how to fix it.
    content: Text(
      kDebugMode
          ? 'This build has no account settings. '
                'Run it with --dart-define-from-file=.env.'
          : "Account services aren't available yet. Please check back soon.",
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Got it'),
      ),
    ],
  ),
);

class AuthFeedback extends StatelessWidget {
  const AuthFeedback({this.error, this.notice, super.key});
  final String? error;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final message = error ?? notice;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          key: const Key('auth-feedback'),
          style: TextStyle(
            color: error == null ? PrayerColors.green : PrayerColors.error,
          ),
        ),
      ),
    );
  }
}
