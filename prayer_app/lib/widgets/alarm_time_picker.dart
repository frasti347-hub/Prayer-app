import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../data/prayer_alarm.dart';
import '../theme/prayer_theme.dart';
import 'alarm_components.dart';
import 'artwork_page.dart';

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
  late int _preferredOffset = widget.initialOffset;
  String? _error;

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  int? get _offset => alarmOffsetMinutes(
    widget.prayerTime,
    // Only clock fields are read; UTC avoids the device's DST normalization.
    DateTime.utc(2000, 1, 1, _hour, _minute),
    preferredOffset: _preferredOffset,
  );

  void _confirm() {
    final offset = _offset;
    if (offset == null) {
      setState(
        () => _error = 'Choose a time within 2 hours of the prayer time.',
      );
      return;
    }
    Navigator.of(context).pop(offset);
  }

  void _selectOffset(int offset) {
    final time = widget.prayerTime.add(Duration(minutes: offset));
    setState(() {
      _hour = time.hour;
      _minute = time.minute;
      _preferredOffset = offset;
      _error = null;
    });
    // Jumping also respects the system's reduced-motion preference.
    _hours.jumpToItem(_hour);
    _minutes.jumpToItem(_minute);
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
        itemExtent: 48,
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
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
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
                const SizedBox(height: 8),
                Text(
                  'Prayer at ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(widget.prayerTime))}. Choose a time within 2 hours.',
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final preset in [
                      (-10, '10 min before'),
                      (0, 'At prayer time'),
                      (10, '10 min after'),
                    ])
                      ChoiceChip(
                        label: Text(preset.$2),
                        selected: _offset == preset.$1,
                        onSelected: (_) => _selectOffset(preset.$1),
                        selectedColor: PrayerColors.gold.withValues(alpha: .15),
                        checkmarkColor: PrayerColors.gold,
                        labelStyle: TextStyle(
                          color: _offset == preset.$1
                              ? PrayerColors.gold
                              : PrayerColors.secondary,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Expanded(child: Center(child: Text('Hour · 24h'))),
                    Expanded(child: Center(child: Text('Minute'))),
                  ],
                ),
                const SizedBox(height: 8),
                PagePanel(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    height: 216,
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: CupertinoTheme(
                        data: CupertinoThemeData(
                          brightness: Theme.of(context).brightness,
                          textTheme: const CupertinoTextThemeData(
                            pickerTextStyle: TextStyle(
                              fontFamily: 'Roboto',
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
                ),
                const SizedBox(height: 20),
                if (_error != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: AlarmNotice(_error!, error: true),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: _actions(),
        ),
      ],
    ),
  );

  Widget _actions() => LayoutBuilder(
    builder: (context, constraints) {
      final stacked =
          constraints.maxWidth < 340 ||
          MediaQuery.textScalerOf(context).scale(16) > 22;
      final cancel = OutlinedButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      );
      final confirm = FilledButton(
        onPressed: _confirm,
        child: const Text('Set time'),
      );
      return stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [confirm, const SizedBox(height: 8), cancel],
            )
          : Row(
              children: [
                Expanded(child: cancel),
                const SizedBox(width: 12),
                Expanded(child: confirm),
              ],
            );
    },
  );
}
