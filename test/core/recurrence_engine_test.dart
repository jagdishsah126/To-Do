import 'package:flutter_test/flutter_test.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';
import 'package:personal_todo/services/recurrence_engine.dart';

void main() {
  const engine = RecurrenceEngine();

  group('RecurrenceEngine', () {
    test('daily recurrence advances one day', () {
      final next = engine.nextOccurrence(
        DateTime(2026, 9, 29, 19),
        const RecurrenceRule(type: RecurrenceType.daily),
      );
      expect(next, DateTime(2026, 9, 30, 19));
    });

    test('daily interval advances multiple days preserving time', () {
      final next = engine.nextOccurrence(
        DateTime(2026, 9, 29, 7, 15),
        const RecurrenceRule(type: RecurrenceType.daily, interval: 3),
      );
      expect(next, DateTime(2026, 10, 2, 7, 15));
    });

    test('weekdays skip weekend', () {
      // Friday 2026-09-25
      final next = engine.nextOccurrence(
        DateTime(2026, 9, 25, 9),
        const RecurrenceRule(type: RecurrenceType.weekdays),
      );
      expect(next!.weekday, DateTime.monday);
      expect(next, DateTime(2026, 9, 28, 9));
    });

    test('weekly interval advances correct weeks', () {
      final next = engine.nextOccurrence(
        DateTime(2026, 9, 25, 9),
        const RecurrenceRule(type: RecurrenceType.weekly, interval: 2),
      );
      expect(next, DateTime(2026, 10, 9, 9));
    });

    test('selected weekdays finds next matching weekday', () {
      // Tuesday -> Wednesday
      final next = engine.nextOccurrence(
        DateTime(2026, 9, 22, 9),
        const RecurrenceRule(
          type: RecurrenceType.selectedWeekdays,
          weekdays: [1, 3, 5],
        ),
      );
      expect(next, DateTime(2026, 9, 23, 9));
    });

    test('selected weekdays skips to next week after last selected day', () {
      // Friday -> Monday
      final next = engine.nextOccurrence(
        DateTime(2026, 9, 25, 9),
        const RecurrenceRule(
          type: RecurrenceType.selectedWeekdays,
          weekdays: [1, 3, 5],
        ),
      );
      expect(next, DateTime(2026, 9, 28, 9));
    });

    test('selected weekdays respects week interval', () {
      // Anchor Monday Sep 21, selected Mon/Wed, every 2 weeks
      final anchor = DateTime(2026, 9, 21, 9);
      final next = engine.nextOccurrence(
        DateTime(2026, 9, 23, 9),
        const RecurrenceRule(
          type: RecurrenceType.selectedWeekdays,
          weekdays: [1, 3],
          interval: 2,
        ),
        anchor: anchor,
      );
      expect(next, DateTime(2026, 10, 5, 9));
    });

    test('monthly recurrence handles month-end anchor', () {
      final anchor = DateTime(2026, 1, 31, 10);
      final feb = engine.nextOccurrence(
        anchor,
        const RecurrenceRule(type: RecurrenceType.monthly),
        anchor: anchor,
      );
      expect(feb, DateTime(2026, 2, 28, 10));

      final mar = engine.nextOccurrence(
        feb!,
        const RecurrenceRule(type: RecurrenceType.monthly),
        anchor: anchor,
      );
      expect(mar, DateTime(2026, 3, 31, 10));
    });

    test('monthly recurrence handles leap year February', () {
      final anchor = DateTime(2024, 1, 31, 10);
      final feb = engine.nextOccurrence(
        anchor,
        const RecurrenceRule(type: RecurrenceType.monthly),
        anchor: anchor,
      );
      expect(feb, DateTime(2024, 2, 29, 10));
    });

    test('monthly recurrence respects interval', () {
      final next = engine.nextOccurrence(
        DateTime(2026, 1, 15, 10),
        const RecurrenceRule(type: RecurrenceType.monthly, interval: 3),
      );
      expect(next, DateTime(2026, 4, 15, 10));
    });

    test('monthly weekday first Monday', () {
      final next = engine.nextOccurrence(
        DateTime(2026, 3, 15, 9),
        const RecurrenceRule(
          type: RecurrenceType.monthlyWeekday,
          weekdays: [1],
          weekOrdinal: 1,
        ),
      );
      expect(next, DateTime(2026, 4, 6, 9));
    });

    test('monthly weekday last Friday', () {
      final next = engine.nextOccurrence(
        DateTime(2026, 3, 15, 9),
        const RecurrenceRule(
          type: RecurrenceType.monthlyWeekday,
          weekdays: [5],
          weekOrdinal: -1,
        ),
      );
      expect(next, DateTime(2026, 4, 24, 9));
    });

    test('yearly recurrence handles leap day', () {
      final anchor = DateTime(2024, 2, 29, 8);
      final next = engine.nextOccurrence(
        anchor,
        const RecurrenceRule(type: RecurrenceType.yearly),
        anchor: anchor,
      );
      expect(next, DateTime(2025, 2, 28, 8));

      final leapAgain = engine.nextOccurrence(
        DateTime(2027, 2, 28, 8),
        const RecurrenceRule(type: RecurrenceType.yearly),
        anchor: anchor,
      );
      expect(leapAgain, DateTime(2028, 2, 29, 8));
    });

    test('nextOccurrenceAfter skips occurrences in the past', () {
      final now = DateTime(2026, 10, 10, 12);
      final next = engine.nextOccurrenceAfter(
        DateTime(2026, 9, 1, 9),
        const RecurrenceRule(type: RecurrenceType.daily),
        now,
      );
      expect(next, DateTime(2026, 10, 11, 9));
    });

    test('end date is inclusive and stops series afterwards', () {
      final rule = RecurrenceRule(
        type: RecurrenceType.daily,
        endDate: DateTime(2026, 10, 2),
      );
      expect(engine.isWithinEndDate(DateTime(2026, 10, 2, 23), rule), isTrue);
      expect(engine.isWithinEndDate(DateTime(2026, 10, 3), rule), isFalse);
      final next = engine.nextOccurrenceAfter(
        DateTime(2026, 10, 2, 9),
        rule,
        DateTime(2026, 10, 1),
      );
      expect(next, isNull);
    });

    test('max occurrence count check', () {
      const rule = RecurrenceRule(
        type: RecurrenceType.daily,
        maxOccurrences: 3,
      );
      expect(engine.isWithinCount(2, rule), isTrue);
      expect(engine.isWithinCount(3, rule), isFalse);
    });

    test('non-recurring rule returns null', () {
      expect(
        engine.nextOccurrence(DateTime(2026, 9, 29), const RecurrenceRule()),
        isNull,
      );
    });
  });
}
