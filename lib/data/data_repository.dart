import 'package:personal_todo/data/app_database.dart';
import 'package:personal_todo/data/data_snapshot.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/attachment.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/subtask.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_note.dart';
import 'package:personal_todo/domain/task_relation.dart';
import 'package:sqflite/sqflite.dart';

/// Reads and replaces the complete local data set atomically.
class DataRepository {
  Future<Database> get _db async => AppDatabase.instance.database;

  Future<AppDataSnapshot> exportSnapshot() async {
    final db = await _db;
    final taskRows = await db.query('tasks');
    final categoryRows = await db.query('categories', orderBy: 'name ASC');
    final tagRows = await db.query('tags', orderBy: 'name ASC');
    final subtaskRows = await db.query('subtasks');
    final noteRows = await db.query('task_notes');
    final attachmentRows = await db.query('attachments');
    final taskTagRows = await db.query('task_tags');
    final dependencyRows = await db.query('task_dependencies');
    final settingRows = await db.query('settings');

    return AppDataSnapshot(
      tasks: taskRows.map(Task.fromMap).toList(),
      categories: categoryRows.map(Category.fromMap).toList(),
      tags: tagRows.map(Tag.fromMap).toList(),
      subtasks: subtaskRows.map(Subtask.fromMap).toList(),
      notes: noteRows.map(TaskNote.fromMap).toList(),
      attachments: attachmentRows.map(Attachment.fromMap).toList(),
      taskTags: taskTagRows.map(TaskTagLink.fromMap).toList(),
      dependencies: dependencyRows.map(TaskDependency.fromMap).toList(),
      settings: AppSettings.fromStorageMap({
        for (final row in settingRows)
          row['key'] as String: row['value'] as String,
      }),
    );
  }

  Future<void> importSnapshot(AppDataSnapshot snapshot) async {
    final db = await _db;
    await db.transaction((txn) async {
      await _clearTables(txn);
      for (final category in snapshot.categories) {
        await txn.insert('categories', category.toMap());
      }
      for (final task in snapshot.tasks) {
        await txn.insert('tasks', task.toMap());
      }
      for (final tag in snapshot.tags) {
        await txn.insert('tags', tag.toMap());
      }
      for (final subtask in snapshot.subtasks) {
        await txn.insert('subtasks', subtask.toMap());
      }
      for (final note in snapshot.notes) {
        await txn.insert('task_notes', note.toMap());
      }
      for (final attachment in snapshot.attachments) {
        await txn.insert('attachments', attachment.toMap());
      }
      for (final link in snapshot.taskTags) {
        await txn.insert(
          'task_tags',
          link.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final dependency in snapshot.dependencies) {
        await txn.insert(
          'task_dependencies',
          dependency.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final entry in snapshot.settings.toStorageMap().entries) {
        await txn.insert(
          'settings',
          {'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Deletes all user data (including settings) and restores default
  /// categories. Destructive: callers must confirm with the user first.
  Future<void> clearAllData() async {
    final db = await _db;
    await db.transaction((txn) async {
      await _clearTables(txn);
    });
    await AppDatabase.instance.seedDefaultCategories(db);
  }

  Future<void> _clearTables(DatabaseExecutor txn) async {
    await txn.delete('task_tags');
    await txn.delete('subtasks');
    await txn.delete('task_notes');
    await txn.delete('attachments');
    await txn.delete('task_dependencies');
    await txn.delete('tasks');
    await txn.delete('tags');
    await txn.delete('categories');
    await txn.delete('settings');
  }
}
