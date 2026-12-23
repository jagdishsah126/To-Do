import 'package:personal_todo/data/app_database.dart';
import 'package:personal_todo/domain/attachment.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';
import 'package:personal_todo/domain/subtask.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_note.dart';
import 'package:personal_todo/domain/task_relation.dart';
import 'package:personal_todo/services/recurrence_engine.dart';
import 'package:sqflite/sqflite.dart';

class TaskRepository {
  TaskRepository({RecurrenceEngine? recurrenceEngine})
      : _recurrence = recurrenceEngine ?? const RecurrenceEngine();

  final RecurrenceEngine _recurrence;

  Future<Database> get _db async => AppDatabase.instance.database;

  Future<List<Task>> getTasksForDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final rows = await (await _db).query(
      'tasks',
      where: 'scheduled_at >= ? AND scheduled_at < ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
      orderBy: 'scheduled_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  Future<List<Task>> getTodayViewTasks({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final startOfDay = DateTime(current.year, current.month, current.day);
    final endOfDay = DateTime(current.year, current.month, current.day + 1);
    final rows = await (await _db).query(
      'tasks',
      where:
          'scheduled_at < ? AND (scheduled_at >= ? OR status IN (?, ?, ?, ?, ?)) '
          'AND status NOT IN (?, ?)',
      whereArgs: [
        endOfDay.toIso8601String(),
        startOfDay.toIso8601String(),
        TaskStatus.upcoming.name,
        TaskStatus.due.name,
        TaskStatus.inProgress.name,
        TaskStatus.snoozed.name,
        TaskStatus.missed.name,
        TaskStatus.archived.name,
        TaskStatus.cancelled.name,
      ],
      orderBy: 'scheduled_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  /// Returns tasks scheduled in the next [days] calendar days starting
  /// tomorrow. For example, `days: 1` returns only tomorrow's tasks.
  Future<List<Task>> getUpcoming({int days = 7}) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day + 1);
    final end = DateTime(now.year, now.month, now.day + 1 + days);
    final rows = await (await _db).query(
      'tasks',
      where:
          'scheduled_at >= ? AND scheduled_at < ? AND status NOT IN (?, ?, ?, ?, ?)',
      whereArgs: [
        start.toIso8601String(),
        end.toIso8601String(),
        TaskStatus.completed.name,
        TaskStatus.skipped.name,
        TaskStatus.archived.name,
        TaskStatus.cancelled.name,
        TaskStatus.missed.name,
      ],
      orderBy: 'scheduled_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  Future<List<Task>> getTasksBetween(DateTime start, DateTime end) async {
    final rows = await (await _db).query(
      'tasks',
      where: 'scheduled_at >= ? AND scheduled_at < ?',
      whereArgs: [start.toIso8601String(), end.toIso8601String()],
      orderBy: 'scheduled_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  Future<List<Task>> search(String query) async {
    final q = '%${query.trim().toLowerCase()}%';
    final rows = await (await _db).rawQuery(
      '''
      SELECT DISTINCT t.* FROM tasks t
      LEFT JOIN categories c ON c.id = t.category_id
      LEFT JOIN task_tags tt ON tt.task_id = t.id
      LEFT JOIN tags tg ON tg.id = tt.tag_id
      LEFT JOIN task_notes n ON n.task_id = t.id
      WHERE LOWER(t.title) LIKE ?
         OR LOWER(t.description) LIKE ?
         OR LOWER(COALESCE(c.name, '')) LIKE ?
         OR LOWER(COALESCE(tg.name, '')) LIKE ?
         OR LOWER(COALESCE(n.content, '')) LIKE ?
      ORDER BY t.scheduled_at DESC
      LIMIT 200
      ''',
      [q, q, q, q, q],
    );
    return rows.map(Task.fromMap).toList();
  }

  Future<Task?> getById(String id) async {
    final rows = await (await _db).query(
      'tasks',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Task.fromMap(rows.first);
  }

  Future<List<Task>> getAll() async {
    final rows = await (await _db).query('tasks', orderBy: 'scheduled_at ASC');
    return rows.map(Task.fromMap).toList();
  }

  Future<List<Task>> getTasksForSeries(String seriesId) async {
    final rows = await (await _db).query(
      'tasks',
      where: 'series_id = ?',
      whereArgs: [seriesId],
      orderBy: 'COALESCE(original_scheduled_at, scheduled_at) ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  Future<int> countTasksInSeries(String seriesId) async {
    final result = await (await _db).rawQuery(
      'SELECT COUNT(*) AS c FROM tasks WHERE series_id = ?',
      [seriesId],
    );
    return (result.first['c'] as int?) ?? 0;
  }

  Future<List<Task>> getPendingReminders() async {
    final rows = await (await _db).query(
      'tasks',
      where: 'status IN (?, ?, ?, ?) AND scheduled_at > ?',
      whereArgs: [
        TaskStatus.upcoming.name,
        TaskStatus.due.name,
        TaskStatus.inProgress.name,
        TaskStatus.snoozed.name,
        DateTime.now().toIso8601String(),
      ],
      orderBy: 'scheduled_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  Future<Task> createTask({
    required String title,
    String description = '',
    required DateTime scheduledAt,
    TaskPriority priority = TaskPriority.normal,
    String? categoryId,
    RecurrenceRule recurrence = const RecurrenceRule(),
    int reminderMinutesBefore = 0,
    String? seriesId,
    int durationMinutes = 0,
    DateTime? recurrenceAnchorAt,
  }) async {
    final now = DateTime.now();
    final id = AppDatabase.instance.uuid.v4();
    final recurring = recurrence.isRecurring;
    final task = Task(
      id: id,
      title: title.trim(),
      description: description.trim(),
      scheduledAt: scheduledAt,
      status: TaskStatus.upcoming,
      priority: priority,
      categoryId: categoryId,
      recurrence: recurrence,
      reminderMinutesBefore: reminderMinutesBefore,
      seriesId: seriesId ?? (recurring ? id : null),
      durationMinutes: durationMinutes,
      originalScheduledAt: recurring ? scheduledAt : null,
      recurrenceAnchorAt:
          recurring ? (recurrenceAnchorAt ?? scheduledAt) : null,
      createdAt: now,
      updatedAt: now,
    );
    await (await _db).insert('tasks', task.toMap());
    return task;
  }

  Future<void> insertTask(Task task) async {
    await (await _db).insert('tasks', task.toMap());
  }

  Future<Task> updateTask(Task task) async {
    final updated = task.copyWith(updatedAt: DateTime.now());
    await (await _db).update(
      'tasks',
      updated.toMap(),
      where: 'id = ?',
      whereArgs: [task.id],
    );
    return updated;
  }

  /// Applies edits with recurring-series scope semantics.
  Future<Task> updateTaskWithScope({
    required Task original,
    required Task edited,
    required RecurrenceEditScope scope,
  }) async {
    final db = await _db;
    final now = DateTime.now();

    if (!original.isRecurring && !edited.recurrence.isRecurring) {
      return updateTask(edited);
    }

    switch (scope) {
      case RecurrenceEditScope.thisOccurrence:
        final single = edited.copyWith(
          status: original.status,
          recurrence: original.recurrence,
          seriesId: original.seriesId,
          clearSeries: original.seriesId == null,
          originalScheduledAt: original.occurrenceDate,
          recurrenceAnchorAt: original.recurrenceAnchorAt,
          updatedAt: now,
        );
        return updateTask(single);

      case RecurrenceEditScope.entireSeries:
        if (!edited.recurrence.isRecurring) {
          final detached = edited.copyWith(
            recurrence: const RecurrenceRule(),
            clearSeries: true,
            clearOriginalScheduledAt: true,
            clearRecurrenceAnchorAt: true,
            updatedAt: now,
          );
          await db.transaction((txn) async {
            await txn.update(
              'tasks',
              detached.toMap(),
              where: 'id = ?',
              whereArgs: [original.id],
            );
            final oldSeriesId = original.seriesId;
            if (oldSeriesId != null) {
              await _deletePendingSeriesRows(
                txn,
                seriesId: oldSeriesId,
                keepTaskId: original.id,
                fromOccurrence: original.occurrenceDate,
              );
            }
          });
          return detached;
        }
        final seriesId = original.seriesId ?? original.id;
        final anchor = edited.scheduledAt;
        final updated = edited.copyWith(
          seriesId: seriesId,
          originalScheduledAt: edited.scheduledAt,
          recurrenceAnchorAt: anchor,
          updatedAt: now,
        );
        await db.transaction((txn) async {
          final pendingRows = await txn.query(
            'tasks',
            where: 'series_id = ? AND id != ? AND status IN (?, ?, ?, ?) '
                'AND COALESCE(original_scheduled_at, scheduled_at) >= ?',
            whereArgs: [
              seriesId,
              original.id,
              TaskStatus.upcoming.name,
              TaskStatus.due.name,
              TaskStatus.snoozed.name,
              TaskStatus.inProgress.name,
              original.occurrenceDate.toIso8601String(),
            ],
            orderBy: 'COALESCE(original_scheduled_at, scheduled_at) ASC',
          );
          final pending = pendingRows.map(Task.fromMap).toList();
          final countRows = await txn.rawQuery(
            'SELECT COUNT(*) AS c FROM tasks WHERE series_id = ?',
            [seriesId],
          );
          final totalBefore = (countRows.first['c'] as int?) ?? 0;
          final historyCount = totalBefore - pending.length;
          final max = updated.recurrence.maxOccurrences;
          final allowedPending = max == null
              ? pending.length
              : (max - historyCount).clamp(0, pending.length);

          await txn.update(
            'tasks',
            updated.toMap(),
            where: 'id = ?',
            whereArgs: [original.id],
          );

          var cursor = anchor;
          final kept = <String>{};
          for (var i = 0; i < pending.length; i++) {
            if (i >= allowedPending) break;
            final candidate = _recurrence.nextOccurrence(
              cursor,
              updated.recurrence,
              anchor: anchor,
            );
            if (candidate == null ||
                !candidate.isAfter(cursor) ||
                !_recurrence.isWithinEndDate(candidate, updated.recurrence)) {
              break;
            }
            final sibling = pending[i];
            final updatedSibling = sibling.copyWith(
              title: updated.title,
              description: updated.description,
              priority: updated.priority,
              categoryId: updated.categoryId,
              clearCategory: updated.categoryId == null,
              recurrence: updated.recurrence,
              reminderMinutesBefore: updated.reminderMinutesBefore,
              durationMinutes: updated.durationMinutes,
              scheduledAt: candidate,
              originalScheduledAt: candidate,
              recurrenceAnchorAt: anchor,
              status: sibling.status == TaskStatus.snoozed
                  ? TaskStatus.upcoming
                  : sibling.status,
              updatedAt: now,
            );
            await txn.update(
              'tasks',
              updatedSibling.toMap(),
              where: 'id = ?',
              whereArgs: [sibling.id],
            );
            kept.add(sibling.id);
            cursor = candidate;
          }
          for (final sibling in pending) {
            if (!kept.contains(sibling.id)) {
              await _deleteTaskRelations(txn, sibling.id);
              await txn.delete(
                'tasks',
                where: 'id = ?',
                whereArgs: [sibling.id],
              );
            }
          }
        });
        return updated;

      case RecurrenceEditScope.thisAndFuture:
        final newSeriesId = AppDatabase.instance.uuid.v4();
        final updated = edited.copyWith(
          seriesId: edited.recurrence.isRecurring ? newSeriesId : null,
          clearSeries: !edited.recurrence.isRecurring,
          originalScheduledAt:
              edited.recurrence.isRecurring ? edited.scheduledAt : null,
          clearOriginalScheduledAt: !edited.recurrence.isRecurring,
          recurrenceAnchorAt:
              edited.recurrence.isRecurring ? edited.scheduledAt : null,
          clearRecurrenceAnchorAt: !edited.recurrence.isRecurring,
          updatedAt: now,
        );
        await db.transaction((txn) async {
          await txn.update(
            'tasks',
            updated.toMap(),
            where: 'id = ?',
            whereArgs: [original.id],
          );
          // Any other pending future occurrences from the old series are
          // removed because the new series starts at this occurrence. Old
          // completed/skipped/missed history is preserved.
          final oldSeriesId = original.seriesId;
          if (oldSeriesId != null) {
            await _deletePendingSeriesRows(
              txn,
              seriesId: oldSeriesId,
              keepTaskId: original.id,
              fromOccurrence: original.occurrenceDate,
            );
          }
        });
        return updated;
    }
  }

  Future<void> _deletePendingSeriesRows(
    DatabaseExecutor txn, {
    required String seriesId,
    required String keepTaskId,
    required DateTime fromOccurrence,
  }) async {
    final rows = await txn.query(
      'tasks',
      where: 'series_id = ? AND id != ? AND status IN (?, ?, ?, ?) '
          'AND COALESCE(original_scheduled_at, scheduled_at) >= ?',
      whereArgs: [
        seriesId,
        keepTaskId,
        TaskStatus.upcoming.name,
        TaskStatus.due.name,
        TaskStatus.snoozed.name,
        TaskStatus.inProgress.name,
        fromOccurrence.toIso8601String(),
      ],
    );
    for (final row in rows) {
      final id = row['id'] as String;
      await _deleteTaskRelations(txn, id);
      await txn.delete('tasks', where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<Task?> complete(String id) async {
    final task = await getById(id);
    if (task == null) return null;
    if (task.status == TaskStatus.completed) return null;

    final completed = task.copyWith(
      status: TaskStatus.completed,
      updatedAt: DateTime.now(),
    );
    await updateTask(completed);
    return _generateNextOccurrence(task);
  }

  Future<Task?> skip(String id) async {
    final task = await getById(id);
    if (task == null) return null;
    if (task.status == TaskStatus.skipped) return null;

    final skipped = task.copyWith(
      status: TaskStatus.skipped,
      updatedAt: DateTime.now(),
    );
    await updateTask(skipped);
    return _generateNextOccurrence(task);
  }

  Future<Task?> _generateNextOccurrence(Task source) async {
    if (!source.isRecurring) return null;

    final seriesId = source.seriesId ?? source.id;
    final count = await countTasksInSeries(seriesId);
    if (!_recurrence.isWithinCount(count, source.recurrence)) return null;

    final now = DateTime.now();
    final anchor = source.recurrenceAnchorAt ?? source.occurrenceDate;
    var cursor = source.occurrenceDate;
    DateTime? next;
    for (var i = 0; i < 1000; i++) {
      final candidate = _recurrence.nextOccurrence(
        cursor,
        source.recurrence,
        anchor: anchor,
      );
      if (candidate == null) return null;
      if (!_recurrence.isWithinEndDate(candidate, source.recurrence)) {
        return null;
      }
      if (candidate.isAfter(now)) {
        next = candidate;
        break;
      }
      if (!candidate.isAfter(cursor)) return null;
      cursor = candidate;
    }
    if (next == null) return null;

    // Avoid duplicate pending occurrences for the same series/date.
    final db = await _db;
    final existing = await db.query(
      'tasks',
      where: 'series_id = ? AND status IN (?, ?, ?)',
      whereArgs: [
        seriesId,
        TaskStatus.upcoming.name,
        TaskStatus.due.name,
        TaskStatus.snoozed.name,
      ],
      limit: 1,
    );
    if (existing.isNotEmpty) return null;

    final nowTs = DateTime.now();
    final nextTask = Task(
      id: AppDatabase.instance.uuid.v4(),
      title: source.title,
      description: source.description,
      scheduledAt: next,
      status: TaskStatus.upcoming,
      priority: source.priority,
      categoryId: source.categoryId,
      recurrence: source.recurrence,
      reminderMinutesBefore: source.reminderMinutesBefore,
      seriesId: seriesId,
      durationMinutes: source.durationMinutes,
      originalScheduledAt: next,
      recurrenceAnchorAt: anchor,
      createdAt: nowTs,
      updatedAt: nowTs,
    );
    await db.insert('tasks', nextTask.toMap());
    return nextTask;
  }

  Future<Task?> snooze(String id, Duration by) async {
    final task = await getById(id);
    if (task == null) return null;
    final next = DateTime.now().add(by);
    return updateTask(
      task.copyWith(
        scheduledAt: next,
        status: TaskStatus.snoozed,
        originalScheduledAt:
            task.isRecurring && task.originalScheduledAt == null
                ? task.scheduledAt
                : task.originalScheduledAt,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<Task?> snoozeUntil(String id, DateTime when) async {
    final task = await getById(id);
    if (task == null) return null;
    return updateTask(
      task.copyWith(
        scheduledAt: when,
        status: TaskStatus.snoozed,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<Task?> reschedule(String id, DateTime when) async {
    final task = await getById(id);
    if (task == null) return null;
    return updateTask(
      task.copyWith(
        scheduledAt: when,
        status: TaskStatus.upcoming,
        originalScheduledAt:
            task.isRecurring && task.originalScheduledAt == null
                ? task.scheduledAt
                : task.originalScheduledAt,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> markUpcoming(String id) async {
    final task = await getById(id);
    if (task == null) return;
    await updateTask(
      task.copyWith(status: TaskStatus.upcoming, updatedAt: DateTime.now()),
    );
  }

  Future<void> deleteTask(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await _deleteTaskRelations(txn, id);
      await txn.delete('tasks', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Deletes a task and returns everything needed to undo the deletion.
  Future<TaskDeleteBundle?> deleteTaskWithBackup(String id) async {
    final db = await _db;
    final task = await getById(id);
    if (task == null) return null;
    final tagRows = await db.query(
      'task_tags',
      where: 'task_id = ?',
      whereArgs: [id],
    );
    final subtaskRows = await db.query(
      'subtasks',
      where: 'task_id = ?',
      whereArgs: [id],
    );
    final noteRows = await db.query(
      'task_notes',
      where: 'task_id = ?',
      whereArgs: [id],
    );
    final attachmentRows = await db.query(
      'attachments',
      where: 'task_id = ?',
      whereArgs: [id],
    );
    final dependencyRows = await db.query(
      'task_dependencies',
      where: 'task_id = ? OR depends_on_task_id = ?',
      whereArgs: [id, id],
    );
    final bundle = TaskDeleteBundle(
      task: task,
      taskTags: tagRows.map(TaskTagLink.fromMap).toList(),
      subtasks: subtaskRows.map(Subtask.fromMap).toList(),
      notes: noteRows.map(TaskNote.fromMap).toList(),
      attachments: attachmentRows.map(Attachment.fromMap).toList(),
      dependencies: dependencyRows.map(TaskDependency.fromMap).toList(),
    );
    await deleteTask(id);
    return bundle;
  }

  /// Re-inserts a task and its related rows after an undoable deletion.
  Future<void> restoreTaskBundle(TaskDeleteBundle bundle) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.insert(
        'tasks',
        bundle.task.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      for (final link in bundle.taskTags) {
        await txn.insert(
          'task_tags',
          link.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final subtask in bundle.subtasks) {
        await txn.insert(
          'subtasks',
          subtask.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final note in bundle.notes) {
        await txn.insert(
          'task_notes',
          note.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final attachment in bundle.attachments) {
        await txn.insert(
          'attachments',
          attachment.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final dependency in bundle.dependencies) {
        await txn.insert(
          'task_dependencies',
          dependency.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  Future<void> _deleteTaskRelations(DatabaseExecutor db, String id) async {
    await db.delete('task_tags', where: 'task_id = ?', whereArgs: [id]);
    await db.delete('subtasks', where: 'task_id = ?', whereArgs: [id]);
    await db.delete('task_notes', where: 'task_id = ?', whereArgs: [id]);
    await db.delete('attachments', where: 'task_id = ?', whereArgs: [id]);
    await db.delete(
      'task_dependencies',
      where: 'task_id = ? OR depends_on_task_id = ?',
      whereArgs: [id, id],
    );
  }

  Future<void> deleteAll() async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('task_tags');
      await txn.delete('subtasks');
      await txn.delete('task_notes');
      await txn.delete('attachments');
      await txn.delete('task_dependencies');
      await txn.delete('tasks');
    });
  }

  Future<void> replaceAll(List<Task> tasks) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('task_tags');
      await txn.delete('subtasks');
      await txn.delete('task_notes');
      await txn.delete('attachments');
      await txn.delete('task_dependencies');
      await txn.delete('tasks');
      for (final task in tasks) {
        await txn.insert('tasks', task.toMap());
      }
    });
  }

  /// Applies the missed-task policy to past-due active tasks.
  /// Returns newly changed tasks (including generated recurring occurrences).
  Future<List<Task>> applyMissedPolicy(
    MissedTaskPolicy policy, {
    DateTime? now,
  }) async {
    if (policy == MissedTaskPolicy.askUser ||
        policy == MissedTaskPolicy.keepOverdue) {
      return const [];
    }
    final current = now ?? DateTime.now();
    final rows = await (await _db).query(
      'tasks',
      where: 'scheduled_at < ? AND status IN (?, ?, ?, ?)',
      whereArgs: [
        current.toIso8601String(),
        TaskStatus.upcoming.name,
        TaskStatus.due.name,
        TaskStatus.inProgress.name,
        TaskStatus.snoozed.name,
      ],
    );
    final changed = <Task>[];
    for (final row in rows) {
      final task = Task.fromMap(row);
      switch (policy) {
        case MissedTaskPolicy.markMissed:
          final missed = await updateTask(
            task.copyWith(status: TaskStatus.missed, updatedAt: current),
          );
          changed.add(missed);
          final next = await _generateNextOccurrence(task);
          if (next != null) changed.add(next);
        case MissedTaskPolicy.moveTomorrow:
          final tomorrow = DateTime(
            current.year,
            current.month,
            current.day + 1,
            task.scheduledAt.hour,
            task.scheduledAt.minute,
          );
          final moved = await updateTask(
            task.copyWith(
              scheduledAt: tomorrow,
              status: TaskStatus.upcoming,
              originalScheduledAt:
                  task.isRecurring && task.originalScheduledAt == null
                      ? task.scheduledAt
                      : task.originalScheduledAt,
              updatedAt: current,
            ),
          );
          changed.add(moved);
        case MissedTaskPolicy.keepOverdue:
        case MissedTaskPolicy.askUser:
          break;
      }
    }
    return changed;
  }

  /// Applies carry-forward policy at a day boundary.
  Future<List<Task>> applyCarryForward(
    CarryForwardPolicy policy, {
    DateTime? now,
  }) async {
    if (policy == CarryForwardPolicy.askUser ||
        policy == CarryForwardPolicy.keepOverdue) {
      return const [];
    }
    final current = now ?? DateTime.now();
    final todayStart = DateTime(current.year, current.month, current.day);
    final rows = await (await _db).query(
      'tasks',
      where: 'scheduled_at < ? AND status IN (?, ?, ?, ?)',
      whereArgs: [
        todayStart.toIso8601String(),
        TaskStatus.upcoming.name,
        TaskStatus.due.name,
        TaskStatus.inProgress.name,
        TaskStatus.snoozed.name,
      ],
    );
    final changed = <Task>[];
    for (final row in rows) {
      final task = Task.fromMap(row);
      switch (policy) {
        case CarryForwardPolicy.moveTomorrow:
          final tomorrow = DateTime(
            current.year,
            current.month,
            current.day + 1,
            task.scheduledAt.hour,
            task.scheduledAt.minute,
          );
          final moved = await updateTask(
            task.copyWith(
              scheduledAt: tomorrow,
              status: TaskStatus.upcoming,
              originalScheduledAt:
                  task.isRecurring && task.originalScheduledAt == null
                      ? task.scheduledAt
                      : task.originalScheduledAt,
              updatedAt: current,
            ),
          );
          changed.add(moved);
        case CarryForwardPolicy.markMissed:
          final missed = await updateTask(
            task.copyWith(status: TaskStatus.missed, updatedAt: current),
          );
          changed.add(missed);
          final next = await _generateNextOccurrence(task);
          if (next != null) changed.add(next);
        case CarryForwardPolicy.keepOverdue:
        case CarryForwardPolicy.askUser:
          break;
      }
    }
    return changed;
  }

  Future<List<Task>> getArchived() async {
    final rows = await (await _db).query(
      'tasks',
      where: 'status = ?',
      whereArgs: [TaskStatus.archived.name],
      orderBy: 'updated_at DESC',
    );
    return rows.map(Task.fromMap).toList();
  }

  Future<void> archiveTask(String id) async {
    final task = await getById(id);
    if (task == null) return;
    await updateTask(
      task.copyWith(status: TaskStatus.archived, updatedAt: DateTime.now()),
    );
  }

  Future<void> restoreTask(String id) async {
    final task = await getById(id);
    if (task == null) return;
    await updateTask(
      task.copyWith(status: TaskStatus.upcoming, updatedAt: DateTime.now()),
    );
  }

  Future<int> getStreakCount() async {
    final weekly = await getDurationStreakCount();
    return weekly.dailyStreak;
  }

  /// Returns current completion streaks computed from the dates tasks were
  /// completed. A streak only stays alive if the latest completion is today
  /// or yesterday (daily) / this week or last week (weekly).
  Future<CompletionStreaks> getDurationStreakCount({DateTime? now}) async {
    final tasks = await getAll();
    final current = now ?? DateTime.now();
    final completedDates = <DateTime>{};
    for (final task in tasks) {
      if (task.isCompleted) {
        final d = task.updatedAt;
        completedDates.add(DateTime.utc(d.year, d.month, d.day));
      }
    }
    if (completedDates.isEmpty) {
      return const CompletionStreaks(dailyStreak: 0, weeklyStreak: 0);
    }

    final sorted = completedDates.toList()..sort();
    final today = DateTime.utc(current.year, current.month, current.day);

    var daily = 0;
    final latestDayDiff = today.difference(sorted.last).inDays;
    if (latestDayDiff >= 0 && latestDayDiff <= 1) {
      daily = 1;
      for (var i = sorted.length - 1; i > 0; i--) {
        final diff = sorted[i].difference(sorted[i - 1]).inDays;
        if (diff == 1) {
          daily++;
        } else {
          break;
        }
      }
    }

    int weekKey(DateTime d) {
      final day = DateTime.utc(d.year, d.month, d.day);
      final monday = day.subtract(Duration(days: day.weekday - 1));
      return monday.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    }

    final weeks = completedDates.map(weekKey).toSet().toList()..sort();
    final currentWeek = weekKey(today);
    var weekly = 0;
    final latestWeekDiff = currentWeek - weeks.last;
    if (latestWeekDiff >= 0 && latestWeekDiff <= 7) {
      weekly = 1;
      for (var i = weeks.length - 1; i > 0; i--) {
        if (weeks[i] - weeks[i - 1] == 7) {
          weekly++;
        } else {
          break;
        }
      }
    }
    return CompletionStreaks(dailyStreak: daily, weeklyStreak: weekly);
  }
}

class CompletionStreaks {
  const CompletionStreaks({
    required this.dailyStreak,
    required this.weeklyStreak,
  });

  final int dailyStreak;
  final int weeklyStreak;
}

/// Captured task + relations used to undo a swipe deletion.
class TaskDeleteBundle {
  const TaskDeleteBundle({
    required this.task,
    required this.taskTags,
    required this.subtasks,
    required this.notes,
    required this.attachments,
    required this.dependencies,
  });

  final Task task;
  final List<TaskTagLink> taskTags;
  final List<Subtask> subtasks;
  final List<TaskNote> notes;
  final List<Attachment> attachments;
  final List<TaskDependency> dependencies;
}

class CategoryRepository {
  Future<Database> get _db async => AppDatabase.instance.database;

  Future<List<Category>> getAll() async {
    final rows = await (await _db).query('categories', orderBy: 'name ASC');
    return rows.map(Category.fromMap).toList();
  }

  Future<void> create(Category category) async {
    await (await _db).insert('categories', category.toMap());
  }

  Future<void> update(Category category) async {
    await (await _db).update(
      'categories',
      category.toMap(),
      where: 'id = ?',
      whereArgs: [category.id],
    );
  }

  Future<void> delete(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update(
        'tasks',
        {'category_id': null},
        where: 'category_id = ?',
        whereArgs: [id],
      );
      await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> replaceAll(List<Category> categories) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('categories');
      for (final c in categories) {
        await txn.insert('categories', c.toMap());
      }
    });
  }
}

class TagRepository {
  Future<Database> get _db async => AppDatabase.instance.database;

  Future<List<Tag>> getAll() async {
    final rows = await (await _db).query('tags', orderBy: 'name ASC');
    return rows.map(Tag.fromMap).toList();
  }

  Future<void> create(Tag tag) async {
    await (await _db).insert('tags', tag.toMap());
  }

  Future<void> update(Tag tag) async {
    await (await _db).update(
      'tags',
      tag.toMap(),
      where: 'id = ?',
      whereArgs: [tag.id],
    );
  }

  Future<void> delete(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('task_tags', where: 'tag_id = ?', whereArgs: [id]);
      await txn.delete('tags', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> addToTask(String taskId, String tagId) async {
    await (await _db).insert(
        'task_tags',
        {
          'task_id': taskId,
          'tag_id': tagId,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeFromTask(String taskId, String tagId) async {
    await (await _db).delete(
      'task_tags',
      where: 'task_id = ? AND tag_id = ?',
      whereArgs: [taskId, tagId],
    );
  }

  Future<List<Tag>> getForTask(String taskId) async {
    final rows = await (await _db).rawQuery(
      'SELECT t.* FROM tags t INNER JOIN task_tags tt ON t.id = tt.tag_id WHERE tt.task_id = ? ORDER BY t.name ASC',
      [taskId],
    );
    return rows.map(Tag.fromMap).toList();
  }

  Future<Map<String, List<String>>> getNamesByTask() async {
    final rows = await (await _db).rawQuery(
      'SELECT tt.task_id, t.name FROM task_tags tt '
      'INNER JOIN tags t ON t.id = tt.tag_id ORDER BY t.name ASC',
    );
    final map = <String, List<String>>{};
    for (final row in rows) {
      final taskId = row['task_id'] as String?;
      final name = row['name'] as String?;
      if (taskId == null || name == null) continue;
      map.putIfAbsent(taskId, () => []).add(name);
    }
    return map;
  }

  Future<Map<String, Set<String>>> getTagIdsByTask() async {
    final rows = await (await _db).query('task_tags');
    final map = <String, Set<String>>{};
    for (final row in rows) {
      final taskId = row['task_id'] as String?;
      final tagId = row['tag_id'] as String?;
      if (taskId == null || tagId == null) continue;
      map.putIfAbsent(taskId, () => <String>{}).add(tagId);
    }
    return map;
  }

  Future<void> setForTask(String taskId, Set<String> tagIds) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('task_tags', where: 'task_id = ?', whereArgs: [taskId]);
      for (final tagId in tagIds) {
        await txn.insert(
            'task_tags',
            {
              'task_id': taskId,
              'tag_id': tagId,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }
}

class SubtaskRepository {
  Future<Database> get _db async => AppDatabase.instance.database;

  Future<Map<String, SubtaskProgress>> getProgressMap() async {
    final rows = await (await _db).rawQuery(
      'SELECT task_id, COUNT(*) AS total, '
      'SUM(CASE WHEN is_completed = 1 THEN 1 ELSE 0 END) AS done '
      'FROM subtasks GROUP BY task_id',
    );
    final map = <String, SubtaskProgress>{};
    for (final row in rows) {
      final taskId = row['task_id'] as String?;
      if (taskId == null) continue;
      map[taskId] = SubtaskProgress(
        done: (row['done'] as int?) ?? 0,
        total: (row['total'] as int?) ?? 0,
      );
    }
    return map;
  }

  Future<List<Subtask>> getForTask(String taskId) async {
    final rows = await (await _db).query(
      'subtasks',
      where: 'task_id = ?',
      whereArgs: [taskId],
      orderBy: 'created_at ASC, rowid ASC',
    );
    return rows.map(Subtask.fromMap).toList();
  }

  Future<void> create(Subtask subtask) async {
    await (await _db).insert('subtasks', subtask.toMap());
  }

  Future<void> update(Subtask subtask) async {
    await (await _db).update(
      'subtasks',
      subtask.toMap(),
      where: 'id = ?',
      whereArgs: [subtask.id],
    );
  }

  Future<void> delete(String id) async {
    await (await _db).delete('subtasks', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteForTask(String taskId) async {
    await (await _db).delete(
      'subtasks',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
  }
}

class TaskNoteRepository {
  Future<Database> get _db async => AppDatabase.instance.database;

  Future<List<TaskNote>> getForTask(String taskId) async {
    final rows = await (await _db).query(
      'task_notes',
      where: 'task_id = ?',
      whereArgs: [taskId],
      orderBy: 'created_at DESC',
    );
    return rows.map(TaskNote.fromMap).toList();
  }

  Future<void> create(TaskNote note) async {
    await (await _db).insert('task_notes', note.toMap());
  }

  Future<void> update(TaskNote note) async {
    await (await _db).update(
      'task_notes',
      note.toMap(),
      where: 'id = ?',
      whereArgs: [note.id],
    );
  }

  Future<void> delete(String id) async {
    await (await _db).delete('task_notes', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteForTask(String taskId) async {
    await (await _db).delete(
      'task_notes',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
  }
}

class AttachmentRepository {
  Future<Database> get _db async => AppDatabase.instance.database;

  Future<List<Attachment>> getForTask(String taskId) async {
    final rows = await (await _db).query(
      'attachments',
      where: 'task_id = ?',
      whereArgs: [taskId],
      orderBy: 'created_at DESC',
    );
    return rows.map(Attachment.fromMap).toList();
  }

  Future<void> create(Attachment attachment) async {
    await (await _db).insert('attachments', attachment.toMap());
  }

  Future<void> delete(String id) async {
    await (await _db).delete('attachments', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteForTask(String taskId) async {
    await (await _db).delete(
      'attachments',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
  }
}

class TaskDependencyRepository {
  Future<Database> get _db async => AppDatabase.instance.database;

  Future<List<TaskDependency>> getAll() async {
    final rows = await (await _db).query('task_dependencies');
    return rows.map(TaskDependency.fromMap).toList();
  }

  Future<List<String>> getDependencies(String taskId) async {
    final rows = await (await _db).query(
      'task_dependencies',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
    return rows.map((r) => r['depends_on_task_id'] as String).toList();
  }

  Future<void> addDependency(String taskId, String dependsOnTaskId) async {
    if (taskId == dependsOnTaskId) return;
    await (await _db).insert(
        'task_dependencies',
        {
          'task_id': taskId,
          'depends_on_task_id': dependsOnTaskId,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> removeDependency(String taskId, String dependsOnTaskId) async {
    await (await _db).delete(
      'task_dependencies',
      where: 'task_id = ? AND depends_on_task_id = ?',
      whereArgs: [taskId, dependsOnTaskId],
    );
  }

  Future<void> removeAllDependencies(String taskId) async {
    await (await _db).delete(
      'task_dependencies',
      where: 'task_id = ? OR depends_on_task_id = ?',
      whereArgs: [taskId, taskId],
    );
  }
}
