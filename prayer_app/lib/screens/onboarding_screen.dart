import 'package:flutter/material.dart';

import '../theme/prayer_theme.dart';
import '../widgets/auth_components.dart';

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
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 32),
          child: Center(child: _OnboardingCopy(page: widget.page)),
        ),
      ),
      FilledButton(onPressed: _busy ? null : _next, child: const Text('Next')),
      // Align the action with the lower authentication button area.
      const SizedBox(height: 54),
    ],
  );
}

class _OnboardingCopy extends StatelessWidget {
  const _OnboardingCopy({required this.page});

  final int page;
  static const _style = TextStyle(
    fontFamily: 'SFRounded',
    fontWeight: FontWeight.w900,
    fontSize: 28,
    height: 1.35,
    color: PrayerColors.text,
  );

  @override
  Widget build(BuildContext context) {
    if (page == 0) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '“Verily, between a man and polytheism and unbelief is the abandonment of prayer.”',
            textAlign: TextAlign.center,
            style: _style.copyWith(fontSize: 22),
          ),
          const SizedBox(height: 12),
          Text(
            '-Sahih Muslim 82',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 40),
          Text(
            'The prayer is the most important activity in our day',
            textAlign: TextAlign.center,
            style: _style.copyWith(fontSize: 24, color: PrayerColors.gold),
          ),
        ],
      );
    }
    return Text(
      page == 1
          ? 'Yet, we ignore it unless persistently reminded of it'
          : 'This can be your persistent reminder right in your pocket',
      textAlign: page == 1 ? TextAlign.center : TextAlign.left,
      style: _style,
    );
  }
}
