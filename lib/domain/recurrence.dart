import 'package:personal_todo/domain/enums.dart';

class RecurrenceRule {
  const RecurrenceRule({
    this.type = RecurrenceType.none,
    this.weekdays = const <int>[],
    this.interval = 1,
    this.endDate,
    this.maxOccurrences,
    this.weekOrdinal,
  });

  final RecurrenceType type;

  /// Dart DateTime.weekday style: 1=Mon ... 7=Sun
  final List<int> weekdays;
  final int interval;

  /// Optional inclusive last date of the series (date part only).
  final DateTime? endDate;

  /// Optional maximum number of materialized occurrences in the series.
  final int? maxOccurrences;

  /// For [RecurrenceType.monthlyWeekday]: 1..4 for first..fourth, -1 for last.
  final int? weekOrdinal;

  bool get isRecurring => type != RecurrenceType.none;

  DateTime? get endDateOnly => endDate == null
      ? null
      : DateTime(endDate!.year, endDate!.month, endDate!.day);

  RecurrenceRule copyWith({
    RecurrenceType? type,
    List<int>? weekdays,
    int? interval,
    DateTime? endDate,
    bool clearEndDate = false,
    int? maxOccurrences,
    bool clearMaxOccurrences = false,
    int? weekOrdinal,
    bool clearWeekOrdinal = false,
  }) {
    return RecurrenceRule(
      type: type ?? this.type,
      weekdays: weekdays ?? this.weekdays,
      interval: interval ?? this.interval,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      maxOccurrences:
          clearMaxOccurrences ? null : (maxOccurrences ?? this.maxOccurrences),
      weekOrdinal: clearWeekOrdinal ? null : (weekOrdinal ?? this.weekOrdinal),
    );
  }

  Map<String, Object?> toMap() => {
        'type': type.name,
        'weekdays': weekdays.join(','),
        'interval': interval,
        'end_date': endDate?.toIso8601String(),
        'max_occurrences': maxOccurrences,
        'week_ordinal': weekOrdinal,
      };

  factory RecurrenceRule.fromMap(Map<String, Object?> map) {
    final rawDays = (map['weekdays'] as String?) ?? '';
    final rawEnd = map['end_date'] as String?;
    return RecurrenceRule(
      type: RecurrenceType.fromStorage((map['type'] as String?) ?? 'none'),
      weekdays: rawDays.isEmpty
          ? const <int>[]
          : _parseWeekdays(rawDays),
      interval: _positiveOrOne(map['interval'] as int?),
      endDate: rawEnd == null || rawEnd.isEmpty ? null : DateTime.tryParse(rawEnd),
      maxOccurrences: _positiveOrNull(map['max_occurrences'] as int?),
      weekOrdinal: _validOrdinal(map['week_ordinal'] as int?),
    );
  }

  static List<int> _parseWeekdays(String raw) => raw
      .split(',')
      .map((e) => int.tryParse(e.trim()) ?? 0)
      .where((e) => e >= 1 && e <= 7)
      .toSet()
      .toList()
    ..sort();

  static int _positiveOrOne(int? value) =>
      value == null || value < 1 ? 1 : value;

  static int? _positiveOrNull(int? value) =>
      value == null || value < 1 ? null : value;

  static int? _validOrdinal(int? value) {
    if (value == null) return null;
    if (value == -1 || (value >= 1 && value <= 4)) return value;
    return null;
  }

  static RecurrenceRule none() => const RecurrenceRule();
}
