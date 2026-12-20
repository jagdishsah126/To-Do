import 'package:flutter/material.dart';
import 'package:nepali_utils/nepali_utils.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/enums.dart';

/// Modal Bikram Sambat calendar picker. Returns the selected date as an AD
/// [DateTime] (local midnight) or `null` when cancelled.
Future<DateTime?> showBsDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
  String? title,
  AppSettings? settings,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (context) => _BsDatePickerDialog(
      initialDate: initialDate,
      firstDate: firstDate ?? DateTime(2000),
      lastDate: lastDate ?? DateTime(2100),
      title: title ?? 'Select date',
      mode: settings?.dateDisplay ?? DateDisplayMode.bsOnly,
      nepali: settings?.language == AppLanguage.nepali,
    ),
  );
}

class _BsDatePickerDialog extends StatefulWidget {
  const _BsDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.title,
    required this.mode,
    required this.nepali,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String title;
  final DateDisplayMode mode;
  final bool nepali;

  @override
  State<_BsDatePickerDialog> createState() => _BsDatePickerDialogState();
}

class _BsDatePickerDialogState extends State<_BsDatePickerDialog> {
  late NepaliDateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    _selected = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );
    final bs = BsDateHelper.toBs(_selected);
    _month = NepaliDateTime(bs.year, bs.month, 1);
  }

  bool _isEnabled(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    final first = DateTime(
      widget.firstDate.year,
      widget.firstDate.month,
      widget.firstDate.day,
    );
    final last = DateTime(
      widget.lastDate.year,
      widget.lastDate.month,
      widget.lastDate.day,
    );
    return !d.isBefore(first) && !d.isAfter(last);
  }

  NepaliDateTime _monthStart(int year, int monthOffset) {
    final totalMonths = (year * 12) + (monthOffset - 1);
    final normalizedYear = totalMonths ~/ 12;
    final normalizedMonth = (totalMonths % 12) + 1;
    return NepaliDateTime(normalizedYear, normalizedMonth, 1);
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = _monthStart(_month.year, _month.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final daysInMonth =
        BsDateHelper.daysInMonth(_month.year, _month.month);
    final firstWeekday = _month.weekday; // 1=Mon ... 7=Sun
    final blanks = firstWeekday - 1;
    final selectedBs = BsDateHelper.toBs(_selected);
    final selectedAd = _selected;

    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: () => _changeMonth(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    BsDateHelper.monthTitle(_month, nepali: widget.nepali),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: () => _changeMonth(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final label in BsDateHelper.weekdayShort)
                  Expanded(
                    child: Center(
                      child: Text(
                        label.substring(0, 1),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1,
              ),
              itemCount: blanks + daysInMonth,
              itemBuilder: (context, index) {
                if (index < blanks) return const SizedBox.shrink();
                final day = index - blanks + 1;
                final bs = NepaliDateTime(_month.year, _month.month, day);
                final ad = BsDateHelper.toAd(bs);
                final enabled = _isEnabled(ad);
                final isSelected = selectedBs.year == bs.year &&
                    selectedBs.month == bs.month &&
                    selectedBs.day == bs.day;
                final isToday = _sameDay(ad, DateTime.now());
                return Padding(
                  padding: const EdgeInsets.all(2),
                  child: Material(
                    color: isSelected
                        ? scheme.primary
                        : isToday
                            ? scheme.primaryContainer
                            : Colors.transparent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: enabled
                          ? () => setState(() => _selected = ad)
                          : null,
                      child: Center(
                        child: Text(
                          '$day',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: !enabled
                                ? scheme.onSurface.withValues(alpha: 0.3)
                                : isSelected
                                    ? scheme.onPrimary
                                    : scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              BsDateHelper.formatTaskDate(
                selectedAd,
                mode: widget.mode,
                withTime: false,
                nepali: widget.nepali,
              ),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected),
          child: const Text('Select'),
        ),
      ],
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
