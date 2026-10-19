import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../data/prayer_alarm.dart';
import '../theme/prayer_theme.dart';

class AlarmTimePicker extends StatefulWidget {
  const AlarmTimePicker({
    required this.prayerTime,
    required this.initialTime,
    required this.initialOffset,
    super.key,
  });

  final DateTime prayerTime;
  final TimeOfDay initialTime;
  final int initialOffset;

  @override
  State<AlarmTimePicker> createState() => _AlarmTimePickerState();
}

class _AlarmTimePickerState extends State<AlarmTimePicker> {
  late int _hour = widget.initialTime.hour;
  late int _minute = widget.initialTime.minute;
  late final _hours = FixedExtentScrollController(initialItem: _hour);
  late final _minutes = FixedExtentScrollController(initialItem: _minute);
  String? _error;

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  void _confirm() {
    final offset = alarmOffsetMinutes(
      widget.prayerTime,
      // Only clock fields are read; UTC avoids the device's DST normalization.
      DateTime.utc(2000, 1, 1, _hour, _minute),
      preferredOffset: widget.initialOffset,
    );
    if (offset == null) {
      setState(
        () => _error = 'Choose a time within 2 hours of the prayer time.',
      );
      return;
    }
    Navigator.of(context).pop(offset);
  }

  Widget _wheel({
    required String label,
    required int count,
    required FixedExtentScrollController controller,
    required ValueChanged<int> onChanged,
  }) => Expanded(
    child: Semantics(
      label: label,
      child: CupertinoPicker(
        scrollController: controller,
        itemExtent: 40,
        looping: true,
        useMagnifier: true,
        magnification: 1.15,
        onSelectedItemChanged: (value) {
          setState(() {
            onChanged(value);
            _error = null;
          });
        },
        children: [
          for (var value = 0; value < count; value++)
            Center(child: Text(value.toString().padLeft(2, '0'))),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Change alarm time',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 216,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: CupertinoTheme(
                data: CupertinoThemeData(
                  brightness: Theme.of(context).brightness,
                  textTheme: const CupertinoTextThemeData(
                    pickerTextStyle: TextStyle(
                      color: PrayerColors.text,
                      fontSize: 24,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    _wheel(
                      label: 'Hour',
                      count: 24,
                      controller: _hours,
                      onChanged: (value) => _hour = value,
                    ),
                    const Text(':', style: TextStyle(fontSize: 24)),
                    _wheel(
                      label: 'Minute',
                      count: 60,
                      controller: _minutes,
                      onChanged: (value) => _minute = value,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: const TextStyle(color: PrayerColors.error),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _confirm,
                  child: const Text('Set time'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
