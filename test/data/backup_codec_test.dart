import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:personal_todo/data/data_snapshot.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/attachment.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';
import 'package:personal_todo/domain/subtask.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_note.dart';
import 'package:personal_todo/domain/task_relation.dart';

AppDataSnapshot buildSnapshot() {
  final now = DateTime(2026, 10, 5, 9);
  return AppDataSnapshot(
    tasks: [
      Task(
        id: 'task-1',
        title: 'Study Math',
        description: 'Chapter 2',
        scheduledAt: DateTime(2026, 10, 6, 19),
        status: TaskStatus.upcoming,
        priority: TaskPriority.high,
        categoryId: 'cat-1',
        recurrence: const RecurrenceRule(
          type: RecurrenceType.weekly,
          interval: 1,
        ),
        reminderMinutesBefore: 10,
        seriesId: 'task-1',
        durationMinutes: 45,
        originalScheduledAt: DateTime(2026, 10, 6, 19),
        recurrenceAnchorAt: DateTime(2026, 10, 6, 19),
        createdAt: now,
        updatedAt: now,
      ),
      Task(
        id: 'task-2',
        title: 'Research',
        scheduledAt: DateTime(2026, 10, 5, 18),
        status: TaskStatus.completed,
        createdAt: now,
        updatedAt: now,
      ),
    ],
    categories: const [
      Category(id: 'cat-1', name: 'Study', colorValue: 0xFF6B4E71),
    ],
    tags: const [Tag(id: 'tag-1', name: 'exam')],
    subtasks: [
      Subtask(
        id: 'sub-1',
        taskId: 'task-1',
        title: 'Read chapter',
        createdAt: now,
      ),
    ],
    notes: [
      TaskNote(id: 'note-1', taskId: 'task-1', content: 'Note', createdAt: now),
    ],
    attachments: [
      Attachment(
        id: 'att-1',
        taskId: 'task-1',
        fileName: 'file.pdf',
        filePath: '/tmp/file.pdf',
        fileSize: 12,
        mimeType: 'application/pdf',
        createdAt: now,
      ),
    ],
    taskTags: const [TaskTagLink(taskId: 'task-1', tagId: 'tag-1')],
    dependencies: const [
      TaskDependency(taskId: 'task-1', dependsOnTaskId: 'task-2'),
    ],
    settings: const AppSettings(theme: ThemePreference.dark),
  );
}

void main() {
  group('AppDataSnapshot validation', () {
    test('roundtrips complete v2 snapshot', () {
      final snapshot = buildSnapshot();
      final decoded = jsonDecode(jsonEncode(snapshot.toJson()));
      final back = AppDataSnapshot.fromJson(decoded);
      expect(back.tasks.length, 2);
      expect(back.tasks.first.title, 'Study Math');
      expect(back.tasks.first.durationMinutes, 45);
      expect(back.categories.single.name, 'Study');
      expect(back.tags.single.name, 'exam');
      expect(back.subtasks.single.taskId, 'task-1');
      expect(back.notes.single.taskId, 'task-1');
      expect(back.attachments.single.fileName, 'file.pdf');
      expect(back.taskTags.single.tagId, 'tag-1');
      expect(back.dependencies.single.dependsOnTaskId, 'task-2');
      expect(back.settings.theme, ThemePreference.dark);
    });

    test('supports legacy version 1 minimal backup', () {
      final v1 = {
        'app': 'personal_todo',
        'version': 1,
        'tasks': [
          {
            'id': 't1',
            'title': 'Legacy task',
            'scheduled_at': '2026-10-06T19:00:00.000',
            'status': 'upcoming',
            'created_at': '2026-10-01T09:00:00.000',
            'updated_at': '2026-10-01T09:00:00.000',
          },
        ],
        'categories': <dynamic>[],
        'settings': {'theme': 'dark'},
      };
      final snapshot = AppDataSnapshot.fromJson(v1);
      expect(snapshot.tasks.single.title, 'Legacy task');
      expect(snapshot.settings.theme, ThemePreference.dark);
    });

    test('rejects non-object, wrong app, and unsupported versions', () {
      expect(() => AppDataSnapshot.fromJson([]), throwsFormatException);
      expect(
        () => AppDataSnapshot.fromJson({'app': 'other', 'version': 2}),
        throwsFormatException,
      );
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 99,
          'tasks': [],
        }),
        throwsFormatException,
      );
    });

    test('rejects missing task list and malformed tasks', () {
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 2,
        }),
        throwsFormatException,
      );
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 2,
          'tasks': [
            {'id': 'bad', 'title': 'x'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('rejects duplicate task ids and empty titles', () {
      final baseTask = {
        'id': 'dup',
        'title': 'A',
        'scheduled_at': '2026-10-06T19:00:00.000',
        'status': 'upcoming',
        'created_at': '2026-10-01T09:00:00.000',
        'updated_at': '2026-10-01T09:00:00.000',
      };
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 2,
          'tasks': [baseTask, baseTask],
        }),
        throwsFormatException,
      );
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 2,
          'tasks': [
            {...baseTask, 'title': '   '},
          ],
        }),
        throwsFormatException,
      );
    });

    test('rejects broken references', () {
      final task = {
        'id': 't1',
        'title': 'A',
        'scheduled_at': '2026-10-06T19:00:00.000',
        'status': 'upcoming',
        'created_at': '2026-10-01T09:00:00.000',
        'updated_at': '2026-10-01T09:00:00.000',
      };
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 2,
          'tasks': [task],
          'tags': [
            {'id': 'tag1', 'name': 'x', 'color_value': 1},
          ],
          'task_tags': [
            {'task_id': 't1', 'tag_id': 'missing'},
          ],
        }),
        throwsFormatException,
      );
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 2,
          'tasks': [task],
          'subtasks': [
            {
              'id': 's1',
              'task_id': 'missing',
              'title': 'x',
              'is_completed': 0,
              'created_at': '2026-10-01T09:00:00.000',
            },
          ],
        }),
        throwsFormatException,
      );
      expect(
        () => AppDataSnapshot.fromJson({
          'app': 'personal_todo',
          'version': 2,
          'tasks': [task],
          'task_dependencies': [
            {'task_id': 't1', 'depends_on_task_id': 'missing'},
          ],
        }),
        throwsFormatException,
      );
    });
  });
}
