import 'package:flutter_test/flutter_test.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/services/reminder_policy.dart';

void main() {
  group('Task serialization', () {
    test('roundtrips all fields including recurrence metadata', () {
      final task = Task(
        id: 'task-1',
        title: 'Study Math',
        description: 'Chapter 2',
        scheduledAt: DateTime(2026, 10, 5, 19),
        status: TaskStatus.upcoming,
        priority: TaskPriority.high,
        categoryId: 'cat-1',
        recurrence: RecurrenceRule(
          type: RecurrenceType.selectedWeekdays,
          weekdays: const [1, 3, 5],
          interval: 2,
          endDate: DateTime(2026, 12, 31),
          maxOccurrences: 12,
          weekOrdinal: 1,
        ),
        reminderMinutesBefore: 10,
        seriesId: 'series-1',
        durationMinutes: 45,
        originalScheduledAt: DateTime(2026, 10, 5, 19),
        recurrenceAnchorAt: DateTime(2026, 10, 5, 19),
        createdAt: DateTime(2026, 9, 1, 8),
        updatedAt: DateTime(2026, 9, 2, 9),
      );

      final back = Task.fromMap(task.toMap());
      expect(back.id, task.id);
      expect(back.title, task.title);
      expect(back.description, task.description);
      expect(back.scheduledAt, task.scheduledAt);
      expect(back.status, task.status);
      expect(back.priority, task.priority);
      expect(back.categoryId, task.categoryId);
      expect(back.recurrence.type, RecurrenceType.selectedWeekdays);
      expect(back.recurrence.weekdays, [1, 3, 5]);
      expect(back.recurrence.interval, 2);
      expect(back.recurrence.endDate, DateTime(2026, 12, 31));
      expect(back.recurrence.maxOccurrences, 12);
      expect(back.reminderMinutesBefore, 10);
      expect(back.seriesId, 'series-1');
      expect(back.durationMinutes, 45);
      expect(back.originalScheduledAt, task.originalScheduledAt);
      expect(back.recurrenceAnchorAt, task.recurrenceAnchorAt);
      expect(back.createdAt, task.createdAt);
      expect(back.updatedAt, task.updatedAt);
    });

    test('missing optional columns use safe defaults', () {
      final task = Task.fromMap({
        'id': 't1',
        'title': 'Legacy',
        'scheduled_at': '2026-10-05T19:00:00.000',
        'status': 'upcoming',
        'created_at': '2026-09-01T08:00:00.000',
        'updated_at': '2026-09-01T08:00:00.000',
      });
      expect(task.description, '');
      expect(task.priority, TaskPriority.normal);
      expect(task.recurrence.type, RecurrenceType.none);
      expect(task.durationMinutes, 0);
    });
  });

  group('AppSettings serialization', () {
    test('roundtrips settings and clamps invalid values', () {
      final settings = AppSettings(
        theme: ThemePreference.dark,
        dateDisplay: DateDisplayMode.bsAndAd,
        defaultReminderMinutes: 15,
        notificationsEnabled: false,
        missedNotificationsEnabled: false,
        recurringNotificationsEnabled: false,
        snoozeMinutes: [5, 20, 45],
        quietHoursEnabled: true,
        quietStartMinute: 23 * 60,
        quietEndMinute: 6 * 60,
        missedPolicy: MissedTaskPolicy.markMissed,
        use24HourClock: true,
        accentColor: 0xFF6C63FF,
        fontSize: 1.2,
        streaksEnabled: false,
        backupReminderEnabled: false,
        lastBackupTimestamp: DateTime(2026, 10, 1, 12),
        carryForwardPolicy: CarryForwardPolicy.moveTomorrow,
        language: AppLanguage.nepali,
        weekStartDay: 7,
        defaultDurationMinutes: 30,
        defaultPriority: TaskPriority.urgent,
        defaultCategoryId: 'cat',
        defaultRecurrenceType: RecurrenceType.weekly,
        layoutDensity: LayoutDensity.compact,
      );
      final back = AppSettings.fromStorageMap(settings.toStorageMap());
      expect(back.theme, settings.theme);
      expect(back.dateDisplay, settings.dateDisplay);
      expect(back.defaultReminderMinutes, 15);
      expect(back.notificationsEnabled, isFalse);
      expect(back.missedNotificationsEnabled, isFalse);
      expect(back.recurringNotificationsEnabled, isFalse);
      expect(back.snoozeMinutes, [5, 20, 45]);
      expect(back.quietHoursEnabled, isTrue);
      expect(back.quietStartMinute, 23 * 60);
      expect(back.quietEndMinute, 6 * 60);
      expect(back.missedPolicy, MissedTaskPolicy.markMissed);
      expect(back.use24HourClock, isTrue);
      expect(back.accentColor, 0xFF6C63FF);
      expect(back.fontSize, 1.2);
      expect(back.streaksEnabled, isFalse);
      expect(back.backupReminderEnabled, isFalse);
      expect(back.lastBackupTimestamp, DateTime(2026, 10, 1, 12));
      expect(back.carryForwardPolicy, CarryForwardPolicy.moveTomorrow);
      expect(back.language, AppLanguage.nepali);
      expect(back.weekStartDay, 7);
      expect(back.defaultDurationMinutes, 30);
      expect(back.defaultPriority, TaskPriority.urgent);
      expect(back.defaultCategoryId, 'cat');
      expect(back.defaultRecurrenceType, RecurrenceType.weekly);
      expect(back.layoutDensity, LayoutDensity.compact);

      final invalid = AppSettings.fromStorageMap({
        'weekStartDay': '99',
        'fontSize': '5',
        'snoozeMinutes': '0,-1,99999',
        'quietStartMinute': '-10',
      });
      expect(invalid.weekStartDay, 1);
      expect(invalid.fontSize, 1.5);
      expect(invalid.snoozeMinutes, [5, 10, 15, 30, 60]);
      expect(invalid.quietStartMinute, 0);
    });
  });

  group('ReminderPolicy', () {
    test('quiet hours wrap across midnight', () {
      final late = DateTime(2026, 10, 5, 23, 0);
      final early = DateTime(2026, 10, 6, 6, 0);
      final day = DateTime(2026, 10, 6, 10, 0);
      expect(
        ReminderPolicy.isInQuietHours(
          late,
          enabled: true,
          startMinute: 22 * 60 + 30,
          endMinute: 7 * 60,
        ),
        isTrue,
      );
      expect(
        ReminderPolicy.isInQuietHours(
          early,
          enabled: true,
          startMinute: 22 * 60 + 30,
          endMinute: 7 * 60,
        ),
        isTrue,
      );
      expect(
        ReminderPolicy.isInQuietHours(
          day,
          enabled: true,
          startMinute: 22 * 60 + 30,
          endMinute: 7 * 60,
        ),
        isFalse,
      );
    });

    test('applyQuietHours pushes to quiet end next day', () {
      final late = DateTime(2026, 10, 5, 23, 0);
      final adjusted = ReminderPolicy.applyQuietHours(
        late,
        enabled: true,
        startMinute: 22 * 60 + 30,
        endMinute: 7 * 60,
      );
      expect(adjusted, DateTime(2026, 10, 6, 7, 0));
    });

    test('applyQuietHours leaves non-quiet and disabled times unchanged', () {
      final noon = DateTime(2026, 10, 6, 12);
      expect(
        ReminderPolicy.applyQuietHours(
          noon,
          enabled: true,
          startMinute: 22 * 60 + 30,
          endMinute: 7 * 60,
        ),
        noon,
      );
      final late = DateTime(2026, 10, 5, 23);
      expect(
        ReminderPolicy.applyQuietHours(
          late,
          enabled: false,
          startMinute: 22 * 60 + 30,
          endMinute: 7 * 60,
        ),
        late,
      );
    });

    test('snoozeUntil adds duration', () {
      final now = DateTime(2026, 10, 5, 23, 50);
      expect(
        ReminderPolicy.snoozeUntil(now, const Duration(minutes: 15)),
        DateTime(2026, 10, 6, 0, 5),
      );
    });
  });
}
