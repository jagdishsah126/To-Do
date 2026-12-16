import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';

class Task {
  const Task({
    required this.id,
    required this.title,
    this.description = '',
    required this.scheduledAt,
    required this.status,
    this.priority = TaskPriority.normal,
    this.categoryId,
    this.recurrence = const RecurrenceRule(),
    this.reminderMinutesBefore = 0,
    this.seriesId,
    this.durationMinutes = 0,
    this.originalScheduledAt,
    this.recurrenceAnchorAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final DateTime scheduledAt;
  final TaskStatus status;
  final TaskPriority priority;
  final String? categoryId;
  final RecurrenceRule recurrence;
  final int reminderMinutesBefore;
  final String? seriesId;

  /// Optional planned duration in minutes.
  final int durationMinutes;

  /// The unmodified occurrence date used to compute the next series occurrence
  /// even when this single occurrence has been edited/rescheduled.
  final DateTime? originalScheduledAt;

  /// The first occurrence date of the series. Used to preserve month-end/day
  /// anchoring for monthly and yearly recurrence rules.
  final DateTime? recurrenceAnchorAt;

  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isCompleted => status == TaskStatus.completed;
  bool get isArchived => status == TaskStatus.archived;
  bool get isCancelled => status == TaskStatus.cancelled;
  bool get isActive =>
      status == TaskStatus.upcoming ||
      status == TaskStatus.due ||
      status == TaskStatus.inProgress ||
      status == TaskStatus.snoozed ||
      status == TaskStatus.missed;

  bool get isRecurring => recurrence.isRecurring;

  DateTime get reminderAt =>
      scheduledAt.subtract(Duration(minutes: reminderMinutesBefore));

  DateTime get occurrenceDate => originalScheduledAt ?? scheduledAt;

  DateTime get seriesAnchor => recurrenceAnchorAt ?? occurrenceDate;

  bool isOverdueAt(DateTime now) =>
      isActive && scheduledAt.isBefore(now);

  Task copyWith({
    String? title,
    String? description,
    DateTime? scheduledAt,
    TaskStatus? status,
    TaskPriority? priority,
    String? categoryId,
    bool clearCategory = false,
    RecurrenceRule? recurrence,
    int? reminderMinutesBefore,
    String? seriesId,
    bool clearSeries = false,
    int? durationMinutes,
    DateTime? originalScheduledAt,
    bool clearOriginalScheduledAt = false,
    DateTime? recurrenceAnchorAt,
    bool clearRecurrenceAnchorAt = false,
    DateTime? updatedAt,
  }) {
    return Task(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      recurrence: recurrence ?? this.recurrence,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      seriesId: clearSeries ? null : (seriesId ?? this.seriesId),
      durationMinutes: durationMinutes ?? this.durationMinutes,
      originalScheduledAt: clearOriginalScheduledAt
          ? null
          : (originalScheduledAt ?? this.originalScheduledAt),
      recurrenceAnchorAt: clearRecurrenceAnchorAt
          ? null
          : (recurrenceAnchorAt ?? this.recurrenceAnchorAt),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'description': description,
        'scheduled_at': scheduledAt.toIso8601String(),
        'status': status.name,
        'priority': priority.name,
        'category_id': categoryId,
        'recurrence_type': recurrence.type.name,
        'recurrence_weekdays': recurrence.weekdays.join(','),
        'recurrence_interval': recurrence.interval,
        'recurrence_end_date': recurrence.endDate?.toIso8601String(),
        'recurrence_max_count': recurrence.maxOccurrences,
        'recurrence_week_ordinal': recurrence.weekOrdinal,
        'reminder_minutes_before': reminderMinutesBefore,
        'series_id': seriesId,
        'duration_minutes': durationMinutes,
        'original_scheduled_at': originalScheduledAt?.toIso8601String(),
        'recurrence_anchor_at': recurrenceAnchorAt?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory Task.fromMap(Map<String, Object?> map) {
    final rawScheduled = map['scheduled_at'] as String;
    final scheduledAt = DateTime.parse(rawScheduled);
    final rawOriginal = map['original_scheduled_at'] as String?;
    final rawAnchor = map['recurrence_anchor_at'] as String?;
    final rawEnd = map['recurrence_end_date'] as String?;

    return Task(
      id: map['id'] as String,
      title: map['title'] as String,
      description: (map['description'] as String?) ?? '',
      scheduledAt: scheduledAt,
      status: TaskStatus.fromStorage(
        (map['status'] as String?) ?? TaskStatus.upcoming.name,
      ),
      priority: TaskPriority.fromStorage((map['priority'] as String?) ?? 'normal'),
      categoryId: map['category_id'] as String?,
      recurrence: RecurrenceRule(
        type: RecurrenceType.fromStorage(
          (map['recurrence_type'] as String?) ?? 'none',
        ),
        weekdays: _parseDays(map['recurrence_weekdays'] as String?),
        interval: _positiveOrOne(map['recurrence_interval'] as int?),
        endDate: rawEnd == null || rawEnd.isEmpty ? null : DateTime.tryParse(rawEnd),
        maxOccurrences: _positiveOrNull(map['recurrence_max_count'] as int?),
        weekOrdinal: _validOrdinal(map['recurrence_week_ordinal'] as int?),
      ),
      reminderMinutesBefore: (map['reminder_minutes_before'] as int?) ?? 0,
      seriesId: map['series_id'] as String?,
      durationMinutes: (map['duration_minutes'] as int?) ?? 0,
      originalScheduledAt: rawOriginal == null || rawOriginal.isEmpty
          ? null
          : DateTime.tryParse(rawOriginal),
      recurrenceAnchorAt: rawAnchor == null || rawAnchor.isEmpty
          ? null
          : DateTime.tryParse(rawAnchor),
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  static List<int> _parseDays(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .where((e) => e >= 1 && e <= 7)
        .toSet()
        .toList()
      ..sort();
  }

  static int _positiveOrOne(int? value) =>
      value == null || value < 1 ? 1 : value;

  static int? _positiveOrNull(int? value) =>
      value == null || value < 1 ? null : value;

  static int? _validOrdinal(int? value) {
    if (value == null) return null;
    if (value == -1 || (value >= 1 && value <= 4)) return value;
    return null;
  }
}
