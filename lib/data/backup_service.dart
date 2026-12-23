import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:personal_todo/data/data_repository.dart';
import 'package:personal_todo/data/data_snapshot.dart';
import 'package:personal_todo/data/settings_repository.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:share_plus/share_plus.dart';

class BackupService {
  BackupService({
    required this.tasks,
    required this.categories,
    required this.settings,
    DataRepository? data,
  }) : _data = data ?? DataRepository();

  final TaskRepository tasks;
  final CategoryRepository categories;
  final SettingsRepository settings;
  final DataRepository _data;

  Future<AppDataSnapshot> createSnapshot() => _data.exportSnapshot();

  /// Serializes all data as pretty-printed versioned JSON and records the
  /// backup timestamp in settings.
  Future<String> exportJsonString() async {
    final snapshot = await _data.exportSnapshot();
    final encoded = const JsonEncoder.withIndent(
      '  ',
    ).convert(snapshot.toJson(exportedAt: DateTime.now()));
    await _markBackupCompleted();
    return encoded;
  }

  /// CSV export of tasks (spreadsheet-friendly). Includes category and tags.
  Future<String> exportCsvString() async {
    final snapshot = await _data.exportSnapshot();
    final categoryNames = {
      for (final category in snapshot.categories) category.id: category.name,
    };
    final tagsByTask = <String, List<String>>{};
    final tagNames = {for (final tag in snapshot.tags) tag.id: tag.name};
    for (final link in snapshot.taskTags) {
      final name = tagNames[link.tagId];
      if (name == null) continue;
      tagsByTask.putIfAbsent(link.taskId, () => []).add(name);
    }

    final buffer = StringBuffer();
    buffer.writeln(
      'id,title,description,scheduled_at,status,priority,category,tags,'
      'recurrence,reminder_minutes_before,duration_minutes,created_at,updated_at',
    );
    for (final task in snapshot.tasks) {
      final row = [
        task.id,
        task.title,
        task.description,
        task.scheduledAt.toIso8601String(),
        task.status.name,
        task.priority.name,
        task.categoryId == null ? '' : (categoryNames[task.categoryId] ?? ''),
        (tagsByTask[task.id] ?? const <String>[]).join(';'),
        task.recurrence.type.name,
        task.reminderMinutesBefore,
        task.durationMinutes,
        task.createdAt.toIso8601String(),
        task.updatedAt.toIso8601String(),
      ];
      buffer.writeln(row.map(_csvCell).join(','));
    }
    await _markBackupCompleted();
    return buffer.toString();
  }

  String _csvCell(Object? value) {
    final text = '${value ?? ''}';
    if (text.contains(',') ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  Future<String> exportToFile() async {
    final json = await exportJsonString();
    final dir = await getTemporaryDirectory();
    final file = File(
      p.join(
        dir.path,
        'personal_todo_backup_${DateTime.now().millisecondsSinceEpoch}.json',
      ),
    );
    await file.writeAsString(json);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    return file.path;
  }

  Future<String> exportCsvToFile() async {
    final csv = await exportCsvString();
    final dir = await getTemporaryDirectory();
    final file = File(
      p.join(
        dir.path,
        'personal_todo_tasks_${DateTime.now().millisecondsSinceEpoch}.csv',
      ),
    );
    await file.writeAsString(csv);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    return file.path;
  }

  /// Returns the number of imported tasks, or `null` when the picker was
  /// cancelled.
  Future<int?> importFromPicker() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.first;
    final raw = file.bytes != null
        ? utf8.decode(file.bytes!)
        : await File(file.path!).readAsString();
    return importFromJsonString(raw);
  }

  /// Parses, validates, and atomically replaces local data from backup JSON.
  Future<int> importFromJsonString(String raw) async {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (e) {
      throw const FormatException(
        'The selected file is not valid JSON. Please choose a Personal Todo backup file.',
      );
    }
    final snapshot = AppDataSnapshot.fromJson(decoded);
    await _data.importSnapshot(snapshot);
    return snapshot.tasks.length;
  }

  Future<void> _markBackupCompleted() async {
    final current = await settings.load();
    await settings.save(current.copyWith(lastBackupTimestamp: DateTime.now()));
  }
}
