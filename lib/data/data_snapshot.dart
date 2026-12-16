import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/attachment.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/subtask.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_note.dart';
import 'package:personal_todo/domain/task_relation.dart';

/// Complete, validated in-memory representation of all user data.
class AppDataSnapshot {
  const AppDataSnapshot({
    required this.tasks,
    required this.categories,
    required this.tags,
    required this.subtasks,
    required this.notes,
    required this.attachments,
    required this.taskTags,
    required this.dependencies,
    required this.settings,
  });

  static const int currentVersion = 2;

  final List<Task> tasks;
  final List<Category> categories;
  final List<Tag> tags;
  final List<Subtask> subtasks;
  final List<TaskNote> notes;
  final List<Attachment> attachments;
  final List<TaskTagLink> taskTags;
  final List<TaskDependency> dependencies;
  final AppSettings settings;

  Map<String, Object?> toJson({DateTime? exportedAt}) => {
        'app': 'personal_todo',
        'version': currentVersion,
        'exportedAt': (exportedAt ?? DateTime.now()).toIso8601String(),
        'tasks': tasks.map((t) => t.toMap()).toList(),
        'categories': categories.map((c) => c.toMap()).toList(),
        'tags': tags.map((t) => t.toMap()).toList(),
        'subtasks': subtasks.map((s) => s.toMap()).toList(),
        'notes': notes.map((n) => n.toMap()).toList(),
        'attachments': attachments.map((a) => a.toMap()).toList(),
        'task_tags': taskTags.map((l) => l.toMap()).toList(),
        'task_dependencies': dependencies.map((d) => d.toMap()).toList(),
        'settings': settings.toStorageMap(),
      };

  /// Parses and validates a decoded backup JSON object.
  ///
  /// Throws [FormatException] with a human-readable explanation when the data
  /// is not a valid Personal Todo backup.
  factory AppDataSnapshot.fromJson(Object? decoded) {
    if (decoded is! Map) {
      throw const FormatException(
        'This file is not valid JSON backup data (expected an object).',
      );
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['app'] != 'personal_todo') {
      throw const FormatException('Not a Personal Todo backup file.');
    }
    final version = map['version'];
    if (version is! int || (version != 1 && version != 2)) {
      throw FormatException(
        'Unsupported backup version: ${version ?? 'missing'}. '
        'Supported versions: 1, 2.',
      );
    }

    final rawTasks = _requireList(map, 'tasks', required: true);
    final rawCategories = _optionalList(map, 'categories');
    final rawTags = _optionalList(map, 'tags');
    final rawSubtasks = _optionalList(map, 'subtasks');
    final rawNotes = _optionalList(map, 'notes');
    final rawAttachments = _optionalList(map, 'attachments');
    final rawTaskTags = _optionalList(map, 'task_tags');
    final rawDependencies = _optionalList(map, 'task_dependencies');
    final rawSettings = map['settings'];
    if (rawSettings != null && rawSettings is! Map) {
      throw const FormatException('Backup settings must be an object.');
    }

    final tasks = <Task>[];
    final taskIds = <String>{};
    for (var i = 0; i < rawTasks.length; i++) {
      final row = rawTasks[i];
      if (row is! Map) {
        throw FormatException('Task #${i + 1} is not a valid object.');
      }
      try {
        final task = Task.fromMap(Map<String, Object?>.from(row));
        if (task.title.trim().isEmpty) {
          throw const FormatException('Task title cannot be empty.');
        }
        if (!taskIds.add(task.id)) {
          throw FormatException('Duplicate task id "${task.id}".');
        }
        tasks.add(task);
      } catch (e) {
        if (e is FormatException) {
          throw FormatException('Invalid task #${i + 1}: ${e.message}');
        }
        throw FormatException('Invalid task #${i + 1}: $e');
      }
    }

    final categories = _parseList<Category>(
      rawCategories,
      'category',
      Category.fromMap,
      (c) => c.id,
    );
    final tags = _parseList<Tag>(
      rawTags,
      'tag',
      Tag.fromMap,
      (t) => t.id,
    );
    final subtasks = _parseList<Subtask>(
      rawSubtasks,
      'subtask',
      Subtask.fromMap,
      (s) => s.id,
    );
    final notes = _parseList<TaskNote>(
      rawNotes,
      'note',
      TaskNote.fromMap,
      (n) => n.id,
    );
    final attachments = _parseList<Attachment>(
      rawAttachments,
      'attachment',
      Attachment.fromMap,
      (a) => a.id,
    );

    final taskTags = <TaskTagLink>[];
    final tagIds = tags.map((t) => t.id).toSet();
    for (var i = 0; i < rawTaskTags.length; i++) {
      final row = rawTaskTags[i];
      if (row is! Map) {
        throw FormatException('Task-tag link #${i + 1} is not an object.');
      }
      try {
        final link = TaskTagLink.fromMap(Map<String, Object?>.from(row));
        if (!taskIds.contains(link.taskId)) {
          throw FormatException(
            'references missing task "${link.taskId}".',
          );
        }
        if (!tagIds.contains(link.tagId)) {
          throw FormatException('references missing tag "${link.tagId}".');
        }
        taskTags.add(link);
      } catch (e) {
        throw FormatException('Invalid task-tag link #${i + 1}: $e');
      }
    }

    final dependencies = <TaskDependency>[];
    for (var i = 0; i < rawDependencies.length; i++) {
      final row = rawDependencies[i];
      if (row is! Map) {
        throw FormatException('Dependency #${i + 1} is not an object.');
      }
      try {
        final dependency =
            TaskDependency.fromMap(Map<String, Object?>.from(row));
        if (!taskIds.contains(dependency.taskId) ||
            !taskIds.contains(dependency.dependsOnTaskId)) {
          throw const FormatException('references a missing task.');
        }
        if (dependency.taskId == dependency.dependsOnTaskId) {
          throw const FormatException('a task cannot depend on itself.');
        }
        dependencies.add(dependency);
      } catch (e) {
        throw FormatException('Invalid dependency #${i + 1}: $e');
      }
    }

    // Validate related entities reference existing tasks.
    for (final sub in subtasks) {
      if (!taskIds.contains(sub.taskId)) {
        throw FormatException(
          'Subtask "${sub.id}" references missing task "${sub.taskId}".',
        );
      }
      if (sub.title.trim().isEmpty) {
        throw const FormatException('Subtask title cannot be empty.');
      }
    }
    for (final note in notes) {
      if (!taskIds.contains(note.taskId)) {
        throw FormatException(
          'Note "${note.id}" references missing task "${note.taskId}".',
        );
      }
    }
    for (final attachment in attachments) {
      if (!taskIds.contains(attachment.taskId)) {
        throw FormatException(
          'Attachment "${attachment.id}" references missing task '
          '"${attachment.taskId}".',
        );
      }
    }

    final settingsMap = <String, String>{};
    if (rawSettings is Map) {
      for (final entry in rawSettings.entries) {
        settingsMap['${entry.key}'] = '${entry.value}';
      }
    }

    return AppDataSnapshot(
      tasks: tasks,
      categories: categories,
      tags: tags,
      subtasks: subtasks,
      notes: notes,
      attachments: attachments,
      taskTags: taskTags,
      dependencies: dependencies,
      settings: AppSettings.fromStorageMap(settingsMap),
    );
  }

  static List<dynamic> _requireList(
    Map<String, dynamic> map,
    String key, {
    required bool required,
  }) {
    if (!map.containsKey(key) || map[key] == null) {
      if (required) {
        throw FormatException('Backup is missing required "$key" list.');
      }
      return const [];
    }
    final value = map[key];
    if (value is! List) {
      throw FormatException('Backup "$key" must be a list.');
    }
    return value;
  }

  static List<dynamic> _optionalList(Map<String, dynamic> map, String key) =>
      _requireList(map, key, required: false);

  static List<T> _parseList<T>(
    List<dynamic> raw,
    String label,
    T Function(Map<String, Object?>) parser,
    String Function(T) idOf,
  ) {
    final result = <T>[];
    final ids = <String>{};
    for (var i = 0; i < raw.length; i++) {
      final row = raw[i];
      if (row is! Map) {
        throw FormatException('$label #${i + 1} is not a valid object.');
      }
      try {
        final item = parser(Map<String, Object?>.from(row));
        if (!ids.add(idOf(item))) {
          throw FormatException('Duplicate $label id "${idOf(item)}".');
        }
        result.add(item);
      } catch (e) {
        throw FormatException('Invalid $label #${i + 1}: $e');
      }
    }
    return result;
  }
}
