import 'dart:math' as math;

import 'package:flutter/material.dart';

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
      body: DecoratedBox(
        decoration: const BoxDecoration(color: PrayerColors.background),
        child: SafeArea(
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
      ),
    );
  }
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

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: enabled
        ? onPressed ?? () => showAuthUnavailable(context, 'Google sign-in')
        : null,
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text('Continue with Google', textAlign: TextAlign.center),
        ),
      ],
    ),
  );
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
  const TermsNote({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        'Learn how your account data is used',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      TextButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Account information'),
            content: const Text(
              'Your email is used to sign you in. Prayer history is saved to your account and is accessible after you sign in.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Got it'),
              ),
            ],
          ),
        ),
        child: const Text(
          'Account information',
          style: TextStyle(fontSize: 12),
        ),
      ),
    ],
  );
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
    content: const Text(
      'Account services arenÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢t available yet. Please check back soon.',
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
