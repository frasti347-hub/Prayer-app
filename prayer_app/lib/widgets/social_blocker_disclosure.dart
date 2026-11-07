import 'package:flutter/material.dart';

const accessibilityDisclosure =
    'PrayerApp uses Accessibility access to detect which app is in the foreground '
    'and cover selected social apps while the current prayer is unconfirmed. '
    'Android grants window-content access so PrayerApp can check which application window has focus, including when switching recent apps. '
    'PrayerApp uses window and package identifiers only; it does not inspect screen text, controls, or screenshots. '
    'App activity and prayer checks stay on your phone and are not uploaded. '
    'Turn off the blocker in PrayerApp or revoke access in Android Settings at any time.';

const audioAccessDisclosure =
    'Notification Access lets PrayerApp pause controllable media sessions from your '
    'selected apps while the current prayer is unconfirmed, including background playback. '
    'PrayerApp does not collect notification content or dismiss notifications. '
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
