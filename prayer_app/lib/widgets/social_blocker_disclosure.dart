import 'package:flutter/material.dart';

const accessibilityDisclosure =
    'Praymate uses Accessibility access to detect which app is in the foreground '
    'and cover selected social apps while the current prayer is unconfirmed. '
    'Android grants window-content access so Praymate can check which application window has focus, including when switching recent apps. '
    'Praymate uses window and package identifiers only; it does not inspect screen text, controls, or screenshots. '
    'App activity and prayer checks stay on your phone and are not uploaded. '
    'Turn off the blocker in Praymate or revoke access in Android Settings at any time.';

const audioAccessDisclosure =
    'Notification Access lets Praymate pause controllable media sessions from your '
    'selected apps while the current prayer is unconfirmed, including background playback. '
    'Praymate does not collect notification content or dismiss notifications. '
    'Other apps and device volume are left alone. Some playback cannot be paused by Android. '
    'Audio pausing is included with blocking; without this access it is unavailable. '
    'You can revoke access in Android Settings at any time.';

Future<bool> showSocialBlockerDisclosure(
  BuildContext context, {
  required bool audio,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(audio ? 'Allow audio pausing' : 'Allow app blocking'),
        content: SingleChildScrollView(
          child: Text(audio ? audioAccessDisclosure : accessibilityDisclosure),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Agree and continue'),
          ),
        ],
      ),
    ) ??
    false;

/// Asked after the blocker is turned off while it still holds its access.
/// [held] names the grants Praymate still has, such as 'Accessibility'.
Future<bool> showSocialBlockerRelease(
  BuildContext context, {
  required List<String> held,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove blocker access?'),
        content: Text(
          'The blocker is off, but Praymate still has ${held.join(' and ')}. '
          'Remove ${held.length == 1 ? 'it' : 'them'} now? Praymate asks again '
          'when you turn the blocker back on.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep access'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove access'),
          ),
        ],
      ),
    ) ??
    false;
