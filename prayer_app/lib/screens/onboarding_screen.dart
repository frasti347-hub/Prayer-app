import 'package:flutter/material.dart';

import '../theme/prayer_theme.dart';
import '../widgets/auth_components.dart';
import '../widgets/prayer_components.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({required this.onCompleted, this.page = 0, super.key});

  final Future<void> Function() onCompleted;
  final int page;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _busy = false;

  Future<void> _next() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.page < 2) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => OnboardingScreen(
              page: widget.page + 1,
              onCompleted: widget.onCompleted,
            ),
          ),
        );
      } else {
        await widget.onCompleted();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to save. Please tap Next to retry.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    showHeader: false,
    children: [
      const SizedBox(height: 12),
      const PrayerBrand(),
      const SizedBox(height: 28),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IllustrationSpace(
              asset: [
                'Images/kaaba_palms-daytime.png',
                'Images/kaaba_palms-evening.png',
                'Images/kaaba_palms-night.png',
              ][widget.page],
            ),
            const SizedBox(height: 16),
            PrayerEyebrow(
              [
                'A daily intention',
                'A gentle nudge',
                'Always with you',
              ][widget.page],
            ),
            const SizedBox(height: 16),
            _OnboardingCopy(page: widget.page),
            const SizedBox(height: 32),
          ],
        ),
      ),
      Row(
        children: [
          for (var index = 0; index < 3; index++) ...[
            if (index > 0) const SizedBox(width: 6),
            Expanded(
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  color: index <= widget.page
                      ? PrayerColors.gold
                      : PrayerColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
          const SizedBox(width: 16),
          Text(
            '${widget.page + 1} / 3',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      const SizedBox(height: 24),
      PrimaryAction(label: 'Next', onPressed: _busy ? null : _next),
      const SizedBox(height: 16),
    ],
  );
}

class _OnboardingCopy extends StatelessWidget {
  const _OnboardingCopy({required this.page});
  final int page;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        [
          'The prayer is the most important activity in our day',
          'Yet, we ignore it unless persistently reminded of it',
          'This can be your persistent reminder right in your pocket',
        ][page],
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 16),
      Text(
        [
          'Give each prayer its place in your daily rhythm.',
          'Let your prayer times bring a little intention back to your day.',
          'Keep your prayer times and your journey together, wherever you go.',
        ][page],
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: PrayerColors.secondary),
      ),
    ],
  );
}
