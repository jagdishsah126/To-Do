import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';

/// Pure recurrence calculation engine. All calculations use local calendar
/// dates/times in AD; display conversion to BS happens elsewhere.
class RecurrenceEngine {
  const RecurrenceEngine();

  /// Returns the next occurrence after [from] according to [rule].
  ///
  /// [anchor] preserves the original series anchor date (month-end day,
  /// yearly month/day, or week alignment for interval > 1).
  DateTime? nextOccurrence(
    DateTime from,
    RecurrenceRule rule, {
    DateTime? anchor,
  }) {
    if (!rule.isRecurring) return null;

    final step = rule.interval <= 0 ? 1 : rule.interval;
    final seriesAnchor = anchor ?? from;

    switch (rule.type) {
      case RecurrenceType.none:
        return null;
      case RecurrenceType.daily:
        return _addDays(from, step);
      case RecurrenceType.weekdays:
        return _nextMatchingWeekday(from, const [1, 2, 3, 4, 5]);
      case RecurrenceType.weekly:
        return _addDays(from, 7 * step);
      case RecurrenceType.selectedWeekdays:
        final days = rule.weekdays.isEmpty
            ? <int>[seriesAnchor.weekday]
            : rule.weekdays.toSet().toList()
          ..sort();
        if (step == 1) {
          return _nextMatchingWeekday(from, days);
        }
        return _nextSelectedWeekdayWithInterval(
          from,
          days,
          step,
          seriesAnchor,
        );
      case RecurrenceType.monthly:
        return _addMonthsAnchored(from, step, seriesAnchor.day);
      case RecurrenceType.monthlyWeekday:
        return _nextMonthlyWeekday(from, rule, step);
      case RecurrenceType.yearly:
        return _addYearsAnchored(from, step, seriesAnchor);
    }
  }

  /// Repeatedly advances until the occurrence is strictly after [after].
  /// Returns null if no occurrence can be computed.
  DateTime? nextOccurrenceAfter(
    DateTime from,
    RecurrenceRule rule,
    DateTime after, {
    DateTime? anchor,
  }) {
    var cursor = from;
    for (var i = 0; i < 10000; i++) {
      final next = nextOccurrence(cursor, rule, anchor: anchor);
      if (next == null) return null;
      if (rule.endDateOnly != null &&
          !_dateOnly(next).isAfter(rule.endDateOnly!)) {
        if (next.isAfter(after)) return next;
      } else if (rule.endDateOnly != null) {
        return null;
      } else if (next.isAfter(after)) {
        return next;
      }
      if (!next.isAfter(cursor)) return null;
      cursor = next;
    }
    return null;
  }

  /// Whether [candidate] is within the rule's inclusive end date.
  bool isWithinEndDate(DateTime candidate, RecurrenceRule rule) {
    final end = rule.endDateOnly;
    if (end == null) return true;
    return !_dateOnly(candidate).isAfter(end);
  }

  /// Whether a series occurrence count has reached [maxOccurrences].
  bool isWithinCount(int existingOccurrences, RecurrenceRule rule) {
    final max = rule.maxOccurrences;
    if (max == null) return true;
    return existingOccurrences < max;
  }

  DateTime _nextMatchingWeekday(DateTime from, List<int> weekdays) {
    if (weekdays.isEmpty) return _addDays(from, 1);
    final allowed = weekdays.toSet();
    var cursor = _addDays(from, 1);
    for (var i = 0; i < 14; i++) {
      if (allowed.contains(cursor.weekday)) {
        return DateTime(
          cursor.year,
          cursor.month,
          cursor.day,
          from.hour,
          from.minute,
        );
      }
      cursor = _addDays(cursor, 1);
    }
    return cursor;
  }

  DateTime _nextSelectedWeekdayWithInterval(
    DateTime from,
    List<int> weekdays,
    int weekStep,
    DateTime anchor,
  ) {
    final allowed = weekdays.toSet();
    final anchorWeekStart = _startOfWeek(anchor);
    var cursor = _addDays(from, 1);
    for (var i = 0; i < 7 * weekStep * 8; i++) {
      if (allowed.contains(cursor.weekday)) {
        final weekStart = _startOfWeek(cursor);
        final weeks = weekStart.difference(anchorWeekStart).inDays ~/ 7;
        if (weeks >= 0 && weeks % weekStep == 0) {
          return DateTime(
            cursor.year,
            cursor.month,
            cursor.day,
            from.hour,
            from.minute,
          );
        }
      }
      cursor = _addDays(cursor, 1);
    }
    return cursor;
  }

  DateTime _addMonthsAnchored(DateTime from, int months, int anchorDay) {
    final totalMonths = from.year * 12 + (from.month - 1) + months;
    final year = totalMonths ~/ 12;
    final month = totalMonths % 12 + 1;
    final day = anchorDay.clamp(1, _daysInMonth(year, month));
    return DateTime(year, month, day, from.hour, from.minute);
  }

  DateTime _addYearsAnchored(DateTime from, int years, DateTime anchor) {
    final year = from.year + years;
    final day = anchor.day.clamp(1, _daysInMonth(year, anchor.month));
    return DateTime(year, anchor.month, day, from.hour, from.minute);
  }

  DateTime _nextMonthlyWeekday(DateTime from, RecurrenceRule rule, int months) {
    final targetTotal = from.year * 12 + (from.month - 1) + months;
    final year = targetTotal ~/ 12;
    final month = targetTotal % 12 + 1;
    final weekday = rule.weekdays.isEmpty ? from.weekday : rule.weekdays.first;
    final ordinal = rule.weekOrdinal ?? 1;
    final days = _daysInMonth(year, month);
    int day;
    if (ordinal == -1) {
      final lastWeekday = DateTime(year, month, days).weekday;
      final offset = (lastWeekday - weekday + 7) % 7;
      day = days - offset;
    } else {
      final firstWeekday = DateTime(year, month, 1).weekday;
      final firstMatch = 1 + (weekday - firstWeekday + 7) % 7;
      day = firstMatch + (ordinal - 1) * 7;
      if (day > days) {
        // Fifth occurrence requested (fallback to last matching weekday).
        final lastWeekday = DateTime(year, month, days).weekday;
        final offset = (lastWeekday - weekday + 7) % 7;
        day = days - offset;
      }
    }
    return DateTime(year, month, day, from.hour, from.minute);
  }

  DateTime _addDays(DateTime from, int days) => DateTime(
        from.year,
        from.month,
        from.day + days,
        from.hour,
        from.minute,
        from.second,
        from.millisecond,
        from.microsecond,
      );

  DateTime _startOfWeek(DateTime date) {
    final dayOnly = DateTime(date.year, date.month, date.day);
    return _addDays(dayOnly, -(dayOnly.weekday - 1));
  }

  DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

  int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;
}
