import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/prayer_theme.dart';

/// A scrollable phone layout that also stays readable with a keyboard or large text.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    required this.children,
    this.showBack = true,
    this.showHeader = true,
    this.showBrand = true,
    super.key,
  });

  final List<Widget> children;
  final bool showBack;
  final bool showHeader;
  final bool showBrand;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF202640),
              PrayerColors.background,
              Color(0xFF171D36),
            ],
            stops: [0, .5, 1],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, constraints.maxHeight - 40),
                        ),
                        child: IntrinsicHeight(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (showHeader)
                                _AuthHeader(
                                  showBack: showBack,
                                  showBrand: showBrand,
                                ),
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
  const _AuthHeader({required this.showBack, required this.showBrand});
  final bool showBack;
  final bool showBrand;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Row(
      children: [
        if (showBack)
          IconButton.outlined(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
            style: IconButton.styleFrom(
              side: const BorderSide(color: PrayerColors.border),
            ),
          )
        else
          const Icon(
            Icons.nightlight_outlined,
            color: PrayerColors.gold,
            size: 25,
          ),
        const Spacer(),
        if (showBack && showBrand)
          const Text(
            'P R A Y E R',
            style: TextStyle(
              color: PrayerColors.secondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    ),
  );
}

/// Intentionally empty: the user will supply the artwork for these hero slots.
/// Replace the child here with an asset when the illustration is available.
class IllustrationSpace extends StatelessWidget {
  const IllustrationSpace({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 220),
      child: const SizedBox(width: double.infinity),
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
  const GoogleAction({super.key});

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: () => showAuthUnavailable(context, 'Google sign-in'),
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('G', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
        SizedBox(width: 12),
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
        'By continuing, you agree to our',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      TextButton(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Terms & privacy'),
            content: const Text(
              'The terms and privacy policy will be available before account registration opens.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Got it'),
              ),
            ],
          ),
        ),
        child: const Text('Terms & privacy', style: TextStyle(fontSize: 12)),
      ),
    ],
  );
}

/// This UI phase must never imply an account was created or a reset email sent.
Future<void> showAuthUnavailable(BuildContext context, String action) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: PrayerColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('$action is coming soon'),
        content: const Text(
          'Account services aren’t available yet. Please check back soon.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
