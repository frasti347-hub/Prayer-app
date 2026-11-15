import 'dart:async';

import 'package:flutter/material.dart';

import '../services/prayer_alarm_service.dart';
import '../theme/prayer_theme.dart';
import '../theme/home_palette.dart';

class HistoryUploadNotice extends StatefulWidget {
  const HistoryUploadNotice({this.onUploaded, super.key});
  final Future<void> Function()? onUploaded;
  @override
  State<HistoryUploadNotice> createState() => _HistoryUploadNoticeState();
}

class _HistoryUploadNoticeState extends State<HistoryUploadNotice> {
  late final AppLifecycleListener _lifecycle;
  int _count = 0;
  bool _busy = false;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_refresh()));
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final count = await OutcomeUploader.instance.failedCount();
      if (mounted) setState(() => _count = count);
    } catch (_) {
      /* Keep the last known notice if storage is temporarily busy. */
    }
  }

  Future<void> _retry() async {
    setState(() => _busy = true);
    try {
      await OutcomeUploader.instance.retry();
      await _refresh();
      await widget.onUploaded?.call();
    } catch (_) {
      // The notice stays while rows remain unsent, so the user can retry again.
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _count == 0
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "History wasn't saved online. Your response is saved on this phone.",
                style: TextStyle(
                  color:
                      Theme.of(context).extension<HomePalette>()?.error ??
                      PrayerColors.error,
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _retry,
                child: Text(_busy ? 'Retrying...' : 'Retry'),
              ),
            ],
          ),
        );
}
