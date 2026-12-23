import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:personal_todo/data/backup_service.dart';
import 'package:personal_todo/data/data_repository.dart';
import 'package:personal_todo/data/settings_repository.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/attachment.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';
import 'package:personal_todo/domain/subtask.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_note.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_database.dart';

void main() {
  late Database db;
  late TaskRepository tasks;
  late CategoryRepository categories;
  late SettingsRepository settings;
  late DataRepository data;

  setUp(() async {
    db = await openTestDatabase();
    tasks = TaskRepository();
    categories = CategoryRepository();
    settings = SettingsRepository();
    data = DataRepository();
  });

  tearDown(() async {
    await closeTestDatabase(db);
  });

  Future<Task> makeFutureTask({
    String title = 'Task',
    Duration offset = const Duration(days: 1),
    RecurrenceRule recurrence = const RecurrenceRule(),
    int maxOccurrences = 100,
  }) {
    final at = DateTime.now().add(offset);
    return tasks.createTask(
      title: title,
      scheduledAt: DateTime(at.year, at.month, at.day, at.hour, at.minute),
      recurrence: recurrence,
    );
  }

  group('Task lifecycle', () {
    test('create, read, update, delete task', () async {
      final task = await tasks.createTask(
        title: '  Study Math  ',
        description: '  Chapter 2  ',
        scheduledAt: DateTime(2027, 1, 10, 19),
        priority: TaskPriority.high,
        durationMinutes: 45,
      );
      expect(task.title, 'Study Math');
      expect(task.description, 'Chapter 2');
      expect(task.durationMinutes, 45);

      final loaded = await tasks.getById(task.id);
      expect(loaded?.title, 'Study Math');

      final updated = await tasks.updateTask(task.copyWith(title: 'Study FEE'));
      expect(updated.title, 'Study FEE');
      expect((await tasks.getById(task.id))?.title, 'Study FEE');

      await tasks.deleteTask(task.id);
      expect(await tasks.getById(task.id), isNull);
    });

    test('complete recurring task generates next occurrence', () async {
      final task = await makeFutureTask(
        recurrence: const RecurrenceRule(type: RecurrenceType.daily),
      );
      final next = await tasks.complete(task.id);
      expect(next, isNotNull);
      expect(next!.scheduledAt, task.scheduledAt.add(const Duration(days: 1)));
      expect(next.seriesId, task.seriesId);
      expect(next.originalScheduledAt, next.scheduledAt);
      expect(next.recurrenceAnchorAt, task.scheduledAt);

      final original = await tasks.getById(task.id);
      expect(original?.status, TaskStatus.completed);
    });

    test('skip recurring task continues series', () async {
      final task = await makeFutureTask(
        recurrence: const RecurrenceRule(type: RecurrenceType.daily),
      );
      final next = await tasks.skip(task.id);
      expect(next, isNotNull);
      expect((await tasks.getById(task.id))?.status, TaskStatus.skipped);
      expect(next!.status, TaskStatus.upcoming);
    });

    test('respects max occurrences limit', () async {
      final task = await makeFutureTask(
        recurrence: const RecurrenceRule(
          type: RecurrenceType.daily,
          maxOccurrences: 2,
        ),
      );
      final second = await tasks.complete(task.id);
      expect(second, isNotNull);
      final third = await tasks.complete(second!.id);
      expect(third, isNull);
      expect(await tasks.getTasksForSeries(task.seriesId!), hasLength(2));
    });

    test('respects recurrence end date', () async {
      final base = DateTime.now().add(const Duration(days: 2));
      final start = DateTime(base.year, base.month, base.day, 9);
      final endDate = DateTime(start.year, start.month, start.day + 1);
      final task = await tasks.createTask(
        title: 'Limited',
        scheduledAt: start,
        recurrence: RecurrenceRule(
          type: RecurrenceType.daily,
          endDate: endDate,
        ),
      );
      final second = await tasks.complete(task.id);
      expect(second, isNotNull);
      expect(second!.scheduledAt.day, endDate.day);
      final third = await tasks.complete(second.id);
      expect(third, isNull);
    });

    test('monthly series keeps anchor day across short months', () async {
      final start = DateTime(2027, 1, 31, 9);
      final task = await tasks.createTask(
        title: 'Monthly',
        scheduledAt: start,
        recurrence: const RecurrenceRule(type: RecurrenceType.monthly),
      );
      final feb = await tasks.complete(task.id);
      expect(feb!.scheduledAt, DateTime(2027, 2, 28, 9));
      expect(feb.recurrenceAnchorAt, DateTime(2027, 1, 31, 9));
    });

    test('snooze and reschedule update status/time', () async {
      final task = await makeFutureTask();
      final snoozed = await tasks.snooze(task.id, const Duration(minutes: 10));
      expect(snoozed!.status, TaskStatus.snoozed);
      expect(snoozed.scheduledAt.isAfter(DateTime.now()), isTrue);

      final when = DateTime(2027, 3, 4, 8, 30);
      final rescheduled = await tasks.reschedule(task.id, when);
      expect(rescheduled!.scheduledAt, when);
      expect(rescheduled.status, TaskStatus.upcoming);
    });

    test('archive and restore', () async {
      final task = await makeFutureTask();
      await tasks.archiveTask(task.id);
      expect((await tasks.getById(task.id))?.status, TaskStatus.archived);
      expect((await tasks.getArchived()).map((t) => t.id), contains(task.id));
      await tasks.restoreTask(task.id);
      expect((await tasks.getById(task.id))?.status, TaskStatus.upcoming);
    });

    test('missed policy marks recurring occurrence missed and advances series',
        () async {
      final past = DateTime.now().subtract(const Duration(hours: 2));
      final task = await tasks.createTask(
        title: 'Missed daily',
        scheduledAt: past,
        recurrence: const RecurrenceRule(type: RecurrenceType.daily),
      );
      final changed = await tasks.applyMissedPolicy(MissedTaskPolicy.markMissed);
      expect(changed, isNotEmpty);
      expect((await tasks.getById(task.id))?.status, TaskStatus.missed);
      final series = await tasks.getTasksForSeries(task.seriesId!);
      expect(series.length, 2);
      expect(series.last.scheduledAt.isAfter(DateTime.now()), isTrue);
    });

    test('missed policy move tomorrow preserves time', () async {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final task = await tasks.createTask(
        title: 'Move me',
        scheduledAt: yesterday,
      );
      final changed =
          await tasks.applyMissedPolicy(MissedTaskPolicy.moveTomorrow);
      expect(changed, hasLength(1));
      final moved = await tasks.getById(task.id);
      expect(moved!.scheduledAt.isAfter(DateTime.now()), isTrue);
      expect(moved.scheduledAt.hour, yesterday.hour);
      expect(moved.scheduledAt.minute, yesterday.minute);
    });

    test('carry forward policy moves old tasks to tomorrow', () async {
      final old = DateTime.now().subtract(const Duration(days: 3));
      final task = await tasks.createTask(title: 'Old', scheduledAt: old);
      final changed =
          await tasks.applyCarryForward(CarryForwardPolicy.moveTomorrow);
      expect(changed, hasLength(1));
      final moved = await tasks.getById(task.id);
      expect(moved!.scheduledAt.isAfter(DateTime.now()), isTrue);
      expect(moved.status, TaskStatus.upcoming);
    });
  });

  group('Tab view queries', () {
    Task completedOn(DateTime day, String id) => Task(
          id: id,
          title: id,
          scheduledAt: day,
          status: TaskStatus.completed,
          createdAt: day,
          updatedAt: day,
        );

    test('today view excludes archived and cancelled tasks', () async {
      final now = DateTime.now();
      final todayNoon = DateTime(now.year, now.month, now.day, 12);
      final yesterdayNoon = DateTime(now.year, now.month, now.day - 1, 12);

      final active = await tasks.createTask(
        title: 'Active today',
        scheduledAt: todayNoon,
      );
      final completed = await tasks.createTask(
        title: 'Completed today',
        scheduledAt: todayNoon,
      );
      await tasks.complete(completed.id);
      final archived = await tasks.createTask(
        title: 'Archived today',
        scheduledAt: todayNoon,
      );
      await tasks.archiveTask(archived.id);
      final cancelled = Task(
        id: 'cancelled-today',
        title: 'Cancelled today',
        scheduledAt: todayNoon,
        status: TaskStatus.cancelled,
        createdAt: now,
        updatedAt: now,
      );
      await tasks.insertTask(cancelled);
      final overdue = await tasks.createTask(
        title: 'Overdue',
        scheduledAt: yesterdayNoon,
      );

      final visible = await tasks.getTodayViewTasks();
      final ids = visible.map((t) => t.id).toSet();
      expect(ids, containsAll([active.id, completed.id, overdue.id]));
      expect(ids, isNot(contains(archived.id)));
      expect(ids, isNot(contains(cancelled.id)));
    });

    test(
      'upcoming ranges start tomorrow and exclude inactive statuses',
      () async {
        final now = DateTime.now();
        DateTime dayAt(int offset) =>
            DateTime(now.year, now.month, now.day + offset, 9);

        final todayTask = await tasks.createTask(
          title: 'Today',
          scheduledAt: dayAt(0),
        );
        final tomorrow = await tasks.createTask(
          title: 'Tomorrow',
          scheduledAt: dayAt(1),
        );
        final day7 = await tasks.createTask(
          title: 'Day 7',
          scheduledAt: dayAt(7),
        );
        final day8 = await tasks.createTask(
          title: 'Day 8',
          scheduledAt: dayAt(8),
        );
        final archivedTomorrow = await tasks.createTask(
          title: 'Archived tomorrow',
          scheduledAt: dayAt(1),
        );
        await tasks.archiveTask(archivedTomorrow.id);
        final skippedTomorrow = await tasks.createTask(
          title: 'Skipped tomorrow',
          scheduledAt: dayAt(1),
        );
        await tasks.skip(skippedTomorrow.id);
        final cancelledTomorrow = Task(
          id: 'cancelled-tomorrow',
          title: 'Cancelled tomorrow',
          scheduledAt: dayAt(1),
          status: TaskStatus.cancelled,
          createdAt: now,
          updatedAt: now,
        );
        await tasks.insertTask(cancelledTomorrow);

        final tomorrowOnly = await tasks.getUpcoming(days: 1);
        expect(tomorrowOnly.map((t) => t.id), [tomorrow.id]);

        final nextSeven = await tasks.getUpcoming(days: 7);
        final sevenIds = nextSeven.map((t) => t.id).toSet();
        expect(sevenIds, {tomorrow.id, day7.id});
        expect(sevenIds, isNot(contains(todayTask.id)));
        expect(sevenIds, isNot(contains(day8.id)));
        expect(sevenIds, isNot(contains(archivedTomorrow.id)));
        expect(sevenIds, isNot(contains(skippedTomorrow.id)));
        expect(sevenIds, isNot(contains(cancelledTomorrow.id)));
      },
    );

    test('streaks are current and break when stale', () async {
      final now = DateTime(2026, 12, 20, 12);
      DateTime at(int daysAgo) => DateTime(2026, 12, 20 - daysAgo, 10);

      await tasks.insertTask(completedOn(at(0), 'd0'));
      await tasks.insertTask(completedOn(at(1), 'd1'));
      await tasks.insertTask(completedOn(at(2), 'd2'));
      await tasks.insertTask(completedOn(at(7), 'w1'));

      final current = await tasks.getDurationStreakCount(now: now);
      expect(current.dailyStreak, 3);
      expect(current.weeklyStreak, 2);

      await tasks.deleteAll();
      await tasks.insertTask(completedOn(DateTime(2026, 12, 1, 10), 'old'));
      final stale = await tasks.getDurationStreakCount(now: now);
      expect(stale.dailyStreak, 0);
      expect(stale.weeklyStreak, 0);

      await tasks.deleteAll();
      await tasks.insertTask(completedOn(at(1), 'y1'));
      await tasks.insertTask(completedOn(at(2), 'y2'));
      final yesterday = await tasks.getDurationStreakCount(now: now);
      expect(yesterday.dailyStreak, 2);
    });
  });

  group('Recurrence edit scopes', () {
    test('this occurrence preserves series next date even when moved', () async {
      final task = await makeFutureTask(
        recurrence: const RecurrenceRule(type: RecurrenceType.daily),
      );
      final moved = task.copyWith(
        title: 'Edited once',
        scheduledAt: task.scheduledAt.add(const Duration(hours: 2)),
      );
      final updated = await tasks.updateTaskWithScope(
        original: task,
        edited: moved,
        scope: RecurrenceEditScope.thisOccurrence,
      );
      expect(updated.title, 'Edited once');
      expect(updated.originalScheduledAt, task.scheduledAt);
      expect(updated.seriesId, task.seriesId);

      final next = await tasks.complete(updated.id);
      expect(next, isNotNull);
      expect(next!.scheduledAt, task.scheduledAt.add(const Duration(days: 1)));
    });

    test('this and future splits series while keeping history', () async {
      final task = await makeFutureTask(
        recurrence: const RecurrenceRule(type: RecurrenceType.daily),
      );
      // Complete once to create historical occurrence.
      final second = await tasks.complete(task.id);
      final edited = second!.copyWith(
        title: 'Changed future',
        recurrence: const RecurrenceRule(
          type: RecurrenceType.weekly,
          interval: 1,
        ),
      );
      final newFuture = await tasks.updateTaskWithScope(
        original: second,
        edited: edited,
        scope: RecurrenceEditScope.thisAndFuture,
      );
      expect(newFuture.seriesId, isNot(second.seriesId));
      expect(newFuture.title, 'Changed future');
      final oldHistory = await tasks.getById(task.id);
      expect(oldHistory!.status, TaskStatus.completed);
      expect(oldHistory.title, 'Task');
    });

    test('entire series updates pending occurrence and rule', () async {
      final task = await makeFutureTask(
        recurrence: const RecurrenceRule(type: RecurrenceType.daily),
      );
      final edited = task.copyWith(
        title: 'Series renamed',
        recurrence: const RecurrenceRule(type: RecurrenceType.weekly),
      );
      final updated = await tasks.updateTaskWithScope(
        original: task,
        edited: edited,
        scope: RecurrenceEditScope.entireSeries,
      );
      expect(updated.title, 'Series renamed');
      expect(updated.recurrence.type, RecurrenceType.weekly);
      expect(updated.seriesId, task.seriesId);
    });
  });

  group('Related data and cascade', () {
    test('tags, subtasks, notes, attachments and dependencies are cleaned up',
        () async {
      final task = await makeFutureTask(title: 'Parent');
      final other = await makeFutureTask(title: 'Other');
      final tagRepo = TagRepository();
      final subtaskRepo = SubtaskRepository();
      final noteRepo = TaskNoteRepository();
      final attachmentRepo = AttachmentRepository();
      final dependencyRepo = TaskDependencyRepository();

      final tag = Tag(id: 'tag-custom', name: 'college');
      await tagRepo.create(tag);
      await tagRepo.addToTask(task.id, tag.id);
      expect((await tagRepo.getForTask(task.id)).single.name, 'college');

      await subtaskRepo.create(
        Subtask(id: 'sub-1', taskId: task.id, title: 'Step 1'),
      );
      await noteRepo.create(
        TaskNote(
          id: 'note-1',
          taskId: task.id,
          content: 'Detailed note about physics',
          createdAt: DateTime.now(),
        ),
      );
      await attachmentRepo.create(
        Attachment(
          id: 'att-1',
          taskId: task.id,
          fileName: 'a.txt',
          filePath: '/tmp/a.txt',
          fileSize: 3,
          mimeType: 'text/plain',
          createdAt: DateTime.now(),
        ),
      );
      await dependencyRepo.addDependency(task.id, other.id);

      await tasks.deleteTask(task.id);

      expect(await tagRepo.getForTask(task.id), isEmpty);
      expect(await subtaskRepo.getForTask(task.id), isEmpty);
      expect(await noteRepo.getForTask(task.id), isEmpty);
      expect(await attachmentRepo.getForTask(task.id), isEmpty);
      expect(await dependencyRepo.getDependencies(task.id), isEmpty);
      // Other task still exists.
      expect(await tasks.getById(other.id), isNotNull);
    });

    test('search matches title, description, category, tag and note', () async {
      final category = Category(
        id: 'cat-search',
        name: 'Physics',
        colorValue: 0xFF112233,
      );
      await categories.create(category);
      final task = await tasks.createTask(
        title: 'Lab report',
        description: 'Write calculations',
        scheduledAt: DateTime(2027, 2, 1, 10),
        categoryId: category.id,
      );
      final tagRepo = TagRepository();
      await tagRepo.create(const Tag(id: 'tag-exam', name: 'exam'));
      await tagRepo.addToTask(task.id, 'tag-exam');
      await TaskNoteRepository().create(
        TaskNote(
          id: 'note-search',
          taskId: task.id,
          content: 'remember pendulum formula',
          createdAt: DateTime.now(),
        ),
      );

      expect((await tasks.search('lab')).map((t) => t.id), contains(task.id));
      expect((await tasks.search('calculations')).map((t) => t.id),
          contains(task.id));
      expect((await tasks.search('physics')).map((t) => t.id),
          contains(task.id));
      expect((await tasks.search('exam')).map((t) => t.id), contains(task.id));
      expect((await tasks.search('pendulum')).map((t) => t.id),
          contains(task.id));
      expect(await tasks.search('nonexistent-xyz'), isEmpty);
    });

    test('deleting a category clears task reference instead of dangling id',
        () async {
      final category = const Category(
        id: 'cat-temp',
        name: 'Temp',
        colorValue: 0xFF000000,
      );
      await categories.create(category);
      final task = await tasks.createTask(
        title: 'Categorized',
        scheduledAt: DateTime(2027, 1, 1, 9),
        categoryId: category.id,
      );
      await categories.delete(category.id);
      expect((await tasks.getById(task.id))?.categoryId, isNull);
      expect((await categories.getAll()).any((c) => c.id == category.id), isFalse);
    });
  });

  group('Backup / restore and data integrity', () {
    test('export JSON then import restores complete data set', () async {
      final cat = Category(id: 'cat-custom', name: 'Custom', colorValue: 12);
      await categories.create(cat);
      final task = await tasks.createTask(
        title: 'Backup me',
        description: 'desc',
        scheduledAt: DateTime(2027, 5, 1, 9),
        categoryId: cat.id,
        priority: TaskPriority.urgent,
        durationMinutes: 25,
        recurrence: const RecurrenceRule(type: RecurrenceType.monthly),
      );
      final tagRepo = TagRepository();
      await tagRepo.create(const Tag(id: 'tag-1', name: 'backup'));
      await tagRepo.addToTask(task.id, 'tag-1');
      await SubtaskRepository().create(
        Subtask(id: 'sub-1', taskId: task.id, title: 'Part A'),
      );
      await TaskNoteRepository().create(
        TaskNote(
          id: 'note-1',
          taskId: task.id,
          content: 'Important note',
          createdAt: DateTime.now(),
        ),
      );
      await AttachmentRepository().create(
        Attachment(
          id: 'att-1',
          taskId: task.id,
          fileName: 'doc.pdf',
          filePath: '/docs/doc.pdf',
          fileSize: 123,
          mimeType: 'application/pdf',
          createdAt: DateTime.now(),
        ),
      );
      await settings.save(
        const AppSettings(theme: ThemePreference.dark, use24HourClock: true),
      );
      final service = BackupService(
        tasks: tasks,
        categories: categories,
        settings: settings,
        data: data,
      );
      final jsonString = await service.exportJsonString();

      // Wipe everything, then restore.
      await data.clearAllData();
      expect(await tasks.getAll(), isEmpty);
      expect((await settings.load()).theme, ThemePreference.system);

      final count = await service.importFromJsonString(jsonString);
      expect(count, 1);
      final restored = await tasks.getById(task.id);
      expect(restored?.title, 'Backup me');
      expect(restored?.durationMinutes, 25);
      expect(restored?.recurrence.type, RecurrenceType.monthly);
      expect((await tagRepo.getForTask(task.id)).single.id, 'tag-1');
      expect((await SubtaskRepository().getForTask(task.id)).single.title,
          'Part A');
      expect((await TaskNoteRepository().getForTask(task.id)).single.content,
          'Important note');
      expect((await AttachmentRepository().getForTask(task.id)).single.fileName,
          'doc.pdf');
      expect((await settings.load()).theme, ThemePreference.dark);
      final restoredCategories = await categories.getAll();
      expect(restoredCategories.length, 9);
      expect(restoredCategories.any((c) => c.id == 'cat-custom'), isTrue);
    });

    test('invalid import fails without destroying existing data', () async {
      final task = await makeFutureTask(title: 'Keep me');
      final service = BackupService(
        tasks: tasks,
        categories: categories,
        settings: settings,
        data: data,
      );
      await expectLater(
        service.importFromJsonString('not json at all'),
        throwsFormatException,
      );
      await expectLater(
        service.importFromJsonString(
          jsonEncode({'app': 'personal_todo', 'version': 2, 'tasks': 'bad'}),
        ),
        throwsFormatException,
      );
      expect((await tasks.getById(task.id))?.title, 'Keep me');
    });

    test('clearAllData removes tasks/tags/settings and restores defaults',
        () async {
      await makeFutureTask(title: 'Will go');
      await TagRepository().create(const Tag(id: 't', name: 'x'));
      await settings.save(const AppSettings(theme: ThemePreference.dark));

      await data.clearAllData();

      expect(await tasks.getAll(), isEmpty);
      expect(await TagRepository().getAll(), isEmpty);
      expect((await settings.load()).theme, ThemePreference.system);
      expect((await categories.getAll()).length, 8);
    });

    test('exportCsvString escapes fields and includes header', () async {
      final task = await tasks.createTask(
        title: 'Task, with "quotes"',
        description: 'Line1\nLine2',
        scheduledAt: DateTime(2027, 1, 1, 9),
      );
      final service = BackupService(
        tasks: tasks,
        categories: categories,
        settings: settings,
        data: data,
      );
      final csv = await service.exportCsvString();
      expect(csv.split('\n').first, startsWith('id,title,description,'));
      expect(csv, contains('"Task, with ""quotes"""'));
      expect(csv, contains(task.id));
    });
  });
}
