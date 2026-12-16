import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:personal_todo/core/bs_date.dart';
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
import 'package:personal_todo/features/common/bs_date_picker.dart';
import 'package:personal_todo/services/notification_service.dart';
import 'package:personal_todo/services/warning_service.dart';
import 'package:uuid/uuid.dart';

class TaskEditorPage extends StatefulWidget {
  const TaskEditorPage({
    super.key,
    required this.tasks,
    required this.categories,
    required this.notifications,
    required this.settings,
    this.existing,
    this.initialDate,
  });

  final TaskRepository tasks;
  final CategoryRepository categories;
  final NotificationService notifications;
  final AppSettings settings;
  final Task? existing;
  final DateTime? initialDate;

  @override
  State<TaskEditorPage> createState() => _TaskEditorPageState();
}

class _TaskEditorPageState extends State<TaskEditorPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _intervalController = TextEditingController(text: '1');
  final _maxCountController = TextEditingController();

  late DateTime _date;
  late TimeOfDay _time;
  TaskPriority _priority = TaskPriority.normal;
  RecurrenceType _recurrenceType = RecurrenceType.none;
  final Set<int> _weekdays = {};
  int _recurrenceInterval = 1;
  int _weekOrdinal = 1;
  DateTime? _recurrenceEndDate;
  int? _maxOccurrences;
  int _reminderMinutes = 0;
  int _durationMinutes = 0;
  String? _categoryId;
  RecurrenceEditScope _scope = RecurrenceEditScope.thisOccurrence;

  List<Category> _categories = [];
  List<Tag> _tags = [];
  final Set<String> _selectedTagIds = {};
  List<Subtask> _subtasks = [];
  Set<String> _originalSubtaskIds = {};
  List<TaskNote> _notes = [];
  Set<String> _originalNoteIds = {};
  List<Attachment> _attachments = [];
  Set<String> _originalAttachmentIds = {};
  List<Task> _allTasks = [];
  List<Task> _seriesHistory = [];
  Set<String> _dependencyIds = {};
  bool _saving = false;

  final _subtaskRepo = SubtaskRepository();
  final _noteRepo = TaskNoteRepository();
  final _attachmentRepo = AttachmentRepository();
  final _tagRepo = TagRepository();
  final _dependencyRepo = TaskDependencyRepository();

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final base = existing?.scheduledAt ??
        widget.initialDate ??
        DateTime.now().add(const Duration(minutes: 2));
    _date = DateTime(base.year, base.month, base.day);
    _time = TimeOfDay(hour: base.hour, minute: base.minute);
    if (existing != null) {
      _titleController.text = existing.title;
      _descriptionController.text = existing.description;
      _priority = existing.priority;
      _recurrenceType = existing.recurrence.type;
      _weekdays.addAll(existing.recurrence.weekdays);
      _recurrenceInterval = existing.recurrence.interval;
      _intervalController.text = '${existing.recurrence.interval}';
      _weekOrdinal = existing.recurrence.weekOrdinal ?? 1;
      _recurrenceEndDate = existing.recurrence.endDate;
      _maxOccurrences = existing.recurrence.maxOccurrences;
      _maxCountController.text =
          _maxOccurrences == null ? '' : '$_maxOccurrences';
      _reminderMinutes = existing.reminderMinutesBefore;
      _durationMinutes = existing.durationMinutes;
      _categoryId = existing.categoryId;
    } else {
      _reminderMinutes = widget.settings.defaultReminderMinutes;
      _durationMinutes = widget.settings.defaultDurationMinutes;
      _priority = widget.settings.defaultPriority;
      _recurrenceType = widget.settings.defaultRecurrenceType;
      _categoryId = widget.settings.defaultCategoryId;
      if (_recurrenceType == RecurrenceType.monthlyWeekday &&
          _weekdays.isEmpty) {
        _weekdays.add(DateTime.now().weekday);
      }
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final cats = await widget.categories.getAll();
      final tags = await _tagRepo.getAll();
      final allTasks = await widget.tasks.getAll();
      final existing = widget.existing;
      List<Subtask> subtasks = [];
      List<TaskNote> notes = [];
      List<Attachment> attachments = [];
      List<Task> seriesHistory = [];
      Set<String> deps = {};
      if (existing != null) {
        subtasks = await _subtaskRepo.getForTask(existing.id);
        notes = await _noteRepo.getForTask(existing.id);
        attachments = await _attachmentRepo.getForTask(existing.id);
        final tagList = await _tagRepo.getForTask(existing.id);
        deps = (await _dependencyRepo.getDependencies(existing.id)).toSet();
        if (existing.seriesId != null) {
          seriesHistory = await widget.tasks
              .getTasksForSeries(existing.seriesId!);
        }
        if (!mounted) return;
        _selectedTagIds
          ..clear()
          ..addAll(tagList.map((t) => t.id));
      }
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _tags = tags;
        _allTasks = allTasks.where((t) => t.id != existing?.id).toList();
        _seriesHistory = seriesHistory;
        _subtasks = subtasks;
        _originalSubtaskIds = subtasks.map((s) => s.id).toSet();
        _notes = notes;
        _originalNoteIds = notes.map((n) => n.id).toSet();
        _attachments = attachments;
        _originalAttachmentIds = attachments.map((a) => a.id).toSet();
        _dependencyIds = deps;
      });
    } catch (e) {
      await WarningService.instance.logError(
        'TaskEditor',
        'Failed to load task details',
        e,
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _intervalController.dispose();
    _maxCountController.dispose();
    super.dispose();
  }

  DateTime get _scheduledAt => DateTime(
        _date.year,
        _date.month,
        _date.day,
        _time.hour,
        _time.minute,
      );

  RecurrenceRule get _rule => RecurrenceRule(
        type: _recurrenceType,
        weekdays: _weekdays.toList()..sort(),
        interval: _recurrenceInterval,
        endDate: _recurrenceEndDate,
        maxOccurrences: _maxOccurrences,
        weekOrdinal:
            _recurrenceType == RecurrenceType.monthlyWeekday ? _weekOrdinal : null,
      );

  Future<void> _pickDate() async {
    final picked = await showBsDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      title: 'Select task date',
      settings: widget.settings,
    );
    if (picked != null) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          alwaysUse24HourFormat: widget.settings.use24HourClock,
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _pickRecurrenceEndDate() async {
    final picked = await showBsDatePicker(
      context: context,
      initialDate: _recurrenceEndDate ?? _date,
      firstDate: _date,
      lastDate: DateTime(2100),
      title: 'Recurrence end date',
      settings: widget.settings,
    );
    if (picked != null) {
      setState(
        () => _recurrenceEndDate =
            DateTime(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _addSubtask() async {
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add subtask'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Subtask title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null || title.isEmpty) return;
    final taskId = widget.existing?.id ?? '';
    setState(() {
      _subtasks.add(
        Subtask(
          id: const Uuid().v4(),
          taskId: taskId,
          title: title,
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  Future<void> _editSubtask(Subtask subtask) async {
    final controller = TextEditingController(text: subtask.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit subtask'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Subtask title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null || title.isEmpty) return;
    setState(() {
      final index = _subtasks.indexWhere((s) => s.id == subtask.id);
      if (index >= 0) _subtasks[index] = subtask.copyWith(title: title);
    });
  }

  Future<void> _addNote() async {
    final controller = TextEditingController();
    final content = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add note'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Note',
            hintText: 'Details, links or references',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (content == null || content.isEmpty) return;
    setState(() {
      _notes.insert(
        0,
        TaskNote(
          id: const Uuid().v4(),
          taskId: widget.existing?.id ?? '',
          content: content,
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  Future<void> _addAttachment() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'attachments'));
      if (!await dir.exists()) await dir.create(recursive: true);
      final added = <Attachment>[];
      for (final file in result.files) {
        final id = const Uuid().v4();
        final safeName = file.name.replaceAll(RegExp(r'[^\w.\- ]'), '_');
        final target = File(p.join(dir.path, '${id}_$safeName'));
        if (file.bytes != null) {
          await target.writeAsBytes(file.bytes!, flush: true);
        } else if (file.path != null) {
          await File(file.path!).copy(target.path);
        } else {
          continue;
        }
        added.add(
          Attachment(
            id: id,
            taskId: widget.existing?.id ?? '',
            fileName: file.name,
            filePath: target.path,
            fileSize: file.size,
            mimeType: _mimeFromName(file.name),
            createdAt: DateTime.now(),
          ),
        );
      }
      if (!mounted || added.isEmpty) return;
      setState(() => _attachments.addAll(added));
    } catch (e) {
      await WarningService.instance.logError(
        'TaskEditor',
        'Failed to attach file',
        e,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not attach file: $e')),
      );
    }
  }

  String _mimeFromName(String name) {
    final ext = p.extension(name).toLowerCase();
    return switch (ext) {
      '.pdf' => 'application/pdf',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.gif' => 'image/gif',
      '.webp' => 'image/webp',
      '.txt' => 'text/plain',
      '.json' => 'application/json',
      '.csv' => 'text/csv',
      '.doc' || '.docx' => 'application/msword',
      '.xls' || '.xlsx' => 'application/vnd.ms-excel',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _addTag() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New tag'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Tag name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    final existing = _tags.any(
      (t) => t.name.toLowerCase() == name.toLowerCase(),
    );
    if (existing) {
      final match = _tags.firstWhere(
        (t) => t.name.toLowerCase() == name.toLowerCase(),
      );
      setState(() => _selectedTagIds.add(match.id));
      return;
    }
    final tag = Tag(id: const Uuid().v4(), name: name);
    await _tagRepo.create(tag);
    if (!mounted) return;
    setState(() {
      _tags = [..._tags, tag]..sort((a, b) => a.name.compareTo(b.name));
      _selectedTagIds.add(tag.id);
    });
  }

  Future<void> _pickDependencies() async {
    final selected = Set<String>.from(_dependencyIds);
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Task dependencies'),
          content: SizedBox(
            width: 320,
            height: 360,
            child: _allTasks.isEmpty
                ? const Center(child: Text('No other tasks available.'))
                : ListView(
                    children: _allTasks
                        .map(
                          (t) => CheckboxListTile(
                            value: selected.contains(t.id),
                            title: Text(t.title),
                            subtitle: Text(
                              BsDateHelper.formatTaskDate(
                                t.scheduledAt,
                                mode: widget.settings.dateDisplay,
                                withTime: false,
                              ),
                            ),
                            onChanged: (v) {
                              setDialogState(() {
                                if (v == true) {
                                  selected.add(t.id);
                                } else {
                                  selected.remove(t.id);
                                }
                              });
                            },
                          ),
                        )
                        .toList(),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      setState(() => _dependencyIds = result);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_recurrenceType == RecurrenceType.selectedWeekdays &&
        _weekdays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one weekday.')),
      );
      return;
    }
    if (_recurrenceType == RecurrenceType.monthlyWeekday &&
        _weekdays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a weekday for monthly recurrence.')),
      );
      return;
    }
    final scheduled = _scheduledAt;
    if (widget.existing == null && scheduled.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot schedule tasks in the past.')),
      );
      return;
    }
    if (_recurrenceType != RecurrenceType.none &&
        _recurrenceEndDate != null &&
        _recurrenceEndDate!.isBefore(DateTime(scheduled.year, scheduled.month, scheduled.day))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Recurrence end date cannot be before the task date.'),
        ),
      );
      return;
    }

    final existing = widget.existing;
    if (existing != null && existing.isRecurring &&
        _scope == RecurrenceEditScope.thisOccurrence &&
        !_sameRule(existing.recurrence, _rule)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Changing recurrence requires "This and future" or "Entire series" scope.',
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.notifications.requestPermission();
      final oldSeriesTasks = existing?.seriesId == null
          ? const <Task>[]
          : await widget.tasks.getTasksForSeries(existing!.seriesId!);
      late Task task;
      if (existing == null) {
        task = await widget.tasks.createTask(
          title: _titleController.text,
          description: _descriptionController.text,
          scheduledAt: scheduled,
          priority: _priority,
          categoryId: _categoryId,
          recurrence: _rule,
          reminderMinutesBefore: _reminderMinutes,
          durationMinutes: _durationMinutes,
        );
      } else {
        final edited = existing.copyWith(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          scheduledAt: scheduled,
          priority: _priority,
          categoryId: _categoryId,
          clearCategory: _categoryId == null,
          recurrence: _rule,
          reminderMinutesBefore: _reminderMinutes,
          durationMinutes: _durationMinutes,
        );
        if (existing.isRecurring) {
          task = await widget.tasks.updateTaskWithScope(
            original: existing,
            edited: edited,
            scope: _scope,
          );
        } else if (_rule.isRecurring) {
          task = await widget.tasks.updateTask(
            edited.copyWith(
              seriesId: existing.seriesId ?? existing.id,
              originalScheduledAt: existing.originalScheduledAt ?? scheduled,
              recurrenceAnchorAt: existing.recurrenceAnchorAt ?? scheduled,
            ),
          );
        } else {
          task = await widget.tasks.updateTask(
            edited.copyWith(
              clearSeries: true,
              clearOriginalScheduledAt: true,
              clearRecurrenceAnchorAt: true,
            ),
          );
        }
        await widget.notifications.cancelTaskReminder(existing.id);
      }
      await _syncRelations(task);
      // Cancel stale reminders for this task, removed siblings and the old
      // series, then schedule every active occurrence in the current series.
      final cancelIds = <String>{task.id};
      cancelIds.addAll(oldSeriesTasks.map((t) => t.id));
      for (final id in cancelIds) {
        await widget.notifications.cancelTaskReminder(id);
      }
      final toSchedule = <String, Task>{task.id: task};
      if (task.seriesId != null) {
        final siblings =
            await widget.tasks.getTasksForSeries(task.seriesId!);
        for (final sibling in siblings) {
          if (sibling.id != task.id && sibling.isActive) {
            toSchedule[sibling.id] = sibling;
          }
        }
      }
      for (final scheduledTask in toSchedule.values) {
        await widget.notifications.scheduleTaskReminder(
          scheduledTask,
          settings: widget.settings,
        );
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      await WarningService.instance.logError(
        'TaskEditor',
        'Failed to save task',
        e,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save: $e')),
      );
      setState(() => _saving = false);
    }
  }

  bool _sameRule(RecurrenceRule a, RecurrenceRule b) {
    if (a.type != b.type ||
        a.interval != b.interval ||
        a.maxOccurrences != b.maxOccurrences ||
        a.weekOrdinal != b.weekOrdinal) {
      return false;
    }
    final endA = a.endDate == null
        ? null
        : DateTime(a.endDate!.year, a.endDate!.month, a.endDate!.day);
    final endB = b.endDate == null
        ? null
        : DateTime(b.endDate!.year, b.endDate!.month, b.endDate!.day);
    if (endA != endB) return false;
    final daysA = a.weekdays.toSet();
    final daysB = b.weekdays.toSet();
    return daysA.length == daysB.length && daysA.containsAll(daysB);
  }

  Future<void> _syncRelations(Task task) async {
    await _tagRepo.setForTask(task.id, _selectedTagIds);

    // Subtasks: reconcile by id to preserve completion/order.
    final currentIds = _subtasks.map((s) => s.id).toSet();
    for (final oldId in _originalSubtaskIds) {
      if (!currentIds.contains(oldId)) {
        await _subtaskRepo.delete(oldId);
      }
    }
    for (final subtask in _subtasks) {
      final normalized = Subtask(
        id: subtask.id,
        taskId: task.id,
        title: subtask.title,
        isCompleted: subtask.isCompleted,
        createdAt: subtask.createdAt,
      );
      if (_originalSubtaskIds.contains(subtask.id)) {
        await _subtaskRepo.update(normalized);
      } else {
        await _subtaskRepo.create(normalized);
      }
    }

    // Notes: create new, delete removed.
    final currentNoteIds = _notes.map((n) => n.id).toSet();
    for (final oldId in _originalNoteIds) {
      if (!currentNoteIds.contains(oldId)) {
        await _noteRepo.delete(oldId);
      }
    }
    for (final note in _notes) {
      if (!_originalNoteIds.contains(note.id)) {
        await _noteRepo.create(
          TaskNote(
            id: note.id,
            taskId: task.id,
            content: note.content,
            createdAt: note.createdAt,
          ),
        );
      }
    }

    // Attachments: create new, delete removed.
    final currentAttachmentIds = _attachments.map((a) => a.id).toSet();
    for (final oldId in _originalAttachmentIds) {
      if (!currentAttachmentIds.contains(oldId)) {
        await _attachmentRepo.delete(oldId);
      }
    }
    for (final attachment in _attachments) {
      if (!_originalAttachmentIds.contains(attachment.id)) {
        await _attachmentRepo.create(
          Attachment(
            id: attachment.id,
            taskId: task.id,
            fileName: attachment.fileName,
            filePath: attachment.filePath,
            fileSize: attachment.fileSize,
            mimeType: attachment.mimeType,
            createdAt: attachment.createdAt,
          ),
        );
      }
    }

    await _dependencyRepo.removeAllDependencies(task.id);
    for (final depId in _dependencyIds) {
      if (depId != task.id) {
        await _dependencyRepo.addDependency(task.id, depId);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final nepali = widget.settings.language == AppLanguage.nepali;
    final dateLabel = BsDateHelper.formatTaskDate(
      _scheduledAt,
      mode: widget.settings.dateDisplay,
      withTime: false,
      use24Hour: widget.settings.use24HourClock,
      nepali: nepali,
    );
    final timeLabel = BsDateHelper.timeLabel(
      _scheduledAt,
      use24Hour: widget.settings.use24HourClock,
    );
    final existing = widget.existing;

    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'New Task' : 'Edit Task'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                minLines: 2,
                maxLines: 4,
                decoration:
                    const InputDecoration(labelText: 'Description (optional)'),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: const Text('Date'),
                subtitle: Text(dateLabel),
                trailing: const Icon(Icons.edit_calendar),
                onTap: _pickDate,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.access_time),
                title: const Text('Time'),
                subtitle: Text(timeLabel),
                trailing: const Icon(Icons.edit),
                onTap: _pickTime,
              ),
              Text(
                'AD: ${DateFormatUtil.formatDate(_scheduledAt)}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<TaskPriority>(
                      initialValue: _priority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: TaskPriority.values
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(p.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _priority = v!),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      initialValue: '$_durationMinutes',
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Duration (min)',
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final n = int.tryParse(v.trim());
                        if (n == null || n < 0 || n > 1440) {
                          return '0-1440';
                        }
                        return null;
                      },
                      onChanged: (v) =>
                          _durationMinutes = int.tryParse(v.trim()) ?? 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('None')),
                  ..._categories.map(
                    (c) => DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ),
                ],
                onChanged: (v) => setState(() => _categoryId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<RecurrenceType>(
                initialValue: _recurrenceType,
                decoration: const InputDecoration(labelText: 'Recurrence'),
                items: RecurrenceType.values
                    .map(
                      (r) => DropdownMenuItem(value: r, child: Text(r.label)),
                    )
                    .toList(),
                onChanged: (v) => setState(() {
                  _recurrenceType = v!;
                  if (_recurrenceType == RecurrenceType.monthlyWeekday &&
                      _weekdays.isEmpty) {
                    _weekdays.add(DateTime.now().weekday);
                  }
                  if (_recurrenceType == RecurrenceType.none) {
                    _recurrenceEndDate = null;
                    _maxOccurrences = null;
                    _maxCountController.clear();
                  }
                }),
              ),
              if (_recurrenceType != RecurrenceType.none) ...[
                const SizedBox(height: 12),
                if (_recurrenceType != RecurrenceType.weekdays &&
                    _recurrenceType != RecurrenceType.monthlyWeekday)
                  TextFormField(
                    controller: _intervalController,
                    decoration: InputDecoration(
                      labelText: _recurrenceType == RecurrenceType.daily
                          ? 'Every X days'
                          : _recurrenceType == RecurrenceType.weekly
                              ? 'Every X weeks'
                              : _recurrenceType == RecurrenceType.monthly
                                  ? 'Every X months'
                                  : _recurrenceType ==
                                          RecurrenceType.selectedWeekdays
                                      ? 'Every X weeks'
                                      : 'Every X years',
                    ),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n < 1 || n > 365) {
                        return 'Must be 1 or more';
                      }
                      return null;
                    },
                    onChanged: (v) {
                      final n = int.tryParse(v.trim());
                      if (n != null && n > 0) _recurrenceInterval = n;
                    },
                  ),
                if (_recurrenceType ==
                        RecurrenceType.selectedWeekdays ||
                    _recurrenceType == RecurrenceType.monthlyWeekday) ...[
                  const SizedBox(height: 8),
                  Text(
                    _recurrenceType == RecurrenceType.monthlyWeekday
                        ? 'Weekday'
                        : 'On weekdays',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final day in [1, 2, 3, 4, 5, 6, 7])
                        FilterChip(
                          label: Text(BsDateHelper.weekdayShort[day - 1]),
                          selected: _weekdays.contains(day),
                          onSelected: (selected) {
                            setState(() {
                              if (_recurrenceType ==
                                  RecurrenceType.monthlyWeekday) {
                                _weekdays
                                  ..clear()
                                  ..add(day);
                              } else if (selected) {
                                _weekdays.add(day);
                              } else {
                                _weekdays.remove(day);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ],
                if (_recurrenceType == RecurrenceType.monthlyWeekday) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _weekOrdinal,
                    decoration: const InputDecoration(
                      labelText: 'Week of month',
                    ),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('First')),
                      DropdownMenuItem(value: 2, child: Text('Second')),
                      DropdownMenuItem(value: 3, child: Text('Third')),
                      DropdownMenuItem(value: 4, child: Text('Fourth')),
                      DropdownMenuItem(value: -1, child: Text('Last')),
                    ],
                    onChanged: (v) => setState(() => _weekOrdinal = v ?? 1),
                  ),
                ],
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_busy),
                  title: const Text('End date (optional)'),
                  subtitle: Text(
                    _recurrenceEndDate == null
                        ? 'Never ends'
                        : BsDateHelper.formatTaskDate(
                            _recurrenceEndDate!,
                            mode: widget.settings.dateDisplay,
                            withTime: false,
                            nepali: nepali,
                          ),
                  ),
                  trailing: _recurrenceEndDate == null
                      ? const Icon(Icons.chevron_right)
                      : IconButton(
                          tooltip: 'Clear end date',
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              setState(() => _recurrenceEndDate = null),
                        ),
                  onTap: _pickRecurrenceEndDate,
                ),
                TextFormField(
                  controller: _maxCountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Maximum occurrences (optional)',
                    hintText: 'Leave blank for never-ending',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final n = int.tryParse(v.trim());
                    if (n == null || n < 1) return 'Must be 1 or more';
                    return null;
                  },
                  onChanged: (v) {
                    final n = int.tryParse(v.trim());
                    setState(() => _maxOccurrences = n);
                  },
                ),
              ],
              if (existing != null && existing.isRecurring) ...[
                const SizedBox(height: 12),
                Text('Apply changes to', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: RecurrenceEditScope.values
                      .map(
                        (scope) => ChoiceChip(
                          label: Text(scope.label),
                          selected: _scope == scope,
                          onSelected: (_) => setState(() => _scope = scope),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _reminderMinutes,
                decoration: const InputDecoration(labelText: 'Reminder'),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('At task time')),
                  DropdownMenuItem(value: 5, child: Text('5 minutes before')),
                  DropdownMenuItem(
                    value: 10,
                    child: Text('10 minutes before'),
                  ),
                  DropdownMenuItem(
                    value: 15,
                    child: Text('15 minutes before'),
                  ),
                  DropdownMenuItem(
                    value: 30,
                    child: Text('30 minutes before'),
                  ),
                  DropdownMenuItem(value: 60, child: Text('1 hour before')),
                ],
                onChanged: (v) => setState(() => _reminderMinutes = v ?? 0),
              ),
              const SizedBox(height: 20),
              _sectionHeader(context, 'Tags', trailing: [
                TextButton.icon(
                  onPressed: _addTag,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New tag'),
                ),
              ]),
              if (_tags.isEmpty)
                Text(
                  'No tags yet. Create one to label tasks.',
                  style: theme.textTheme.bodySmall,
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _tags
                      .map(
                        (tag) => FilterChip(
                          label: Text(tag.name),
                          selected: _selectedTagIds.contains(tag.id),
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedTagIds.add(tag.id);
                              } else {
                                _selectedTagIds.remove(tag.id);
                              }
                            });
                          },
                        ),
                      )
                      .toList(),
                ),
              const SizedBox(height: 20),
              _sectionHeader(context, 'Subtasks (${_subtasks.where((s) => s.isCompleted).length}/${_subtasks.length})', trailing: [
                TextButton.icon(
                  onPressed: _addSubtask,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ]),
              ..._subtasks.map(
                (subtask) => Row(
                  children: [
                    Checkbox(
                      value: subtask.isCompleted,
                      onChanged: (v) {
                        setState(() {
                          final index =
                              _subtasks.indexWhere((s) => s.id == subtask.id);
                          if (index >= 0) {
                            _subtasks[index] = subtask.copyWith(
                              isCompleted: v ?? false,
                            );
                          }
                        });
                      },
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _editSubtask(subtask),
                        child: Text(
                          subtask.title,
                          style: TextStyle(
                            decoration: subtask.isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(
                        () => _subtasks.removeWhere((s) => s.id == subtask.id),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _sectionHeader(context, 'Notes', trailing: [
                TextButton.icon(
                  onPressed: _addNote,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ]),
              ..._notes.map(
                (note) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notes),
                  title: Text(note.content),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(
                      () => _notes.removeWhere((n) => n.id == note.id),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _sectionHeader(context, 'Attachments', trailing: [
                TextButton.icon(
                  onPressed: _addAttachment,
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: const Text('Add'),
                ),
              ]),
              ..._attachments.map(
                (attachment) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.insert_drive_file_outlined),
                  title: Text(attachment.fileName),
                  subtitle: Text(_formatBytes(attachment.fileSize)),
                  trailing: IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(
                      () => _attachments.removeWhere(
                        (a) => a.id == attachment.id,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.account_tree_outlined),
                title: const Text('Dependencies'),
                subtitle: Text(
                  _dependencyIds.isEmpty
                      ? 'None'
                      : '${_dependencyIds.length} task(s)',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickDependencies,
              ),
              if (existing != null &&
                  (existing.isRecurring || _seriesHistory.length > 1)) ...[
                const SizedBox(height: 16),
                _sectionHeader(context, 'History'),
                if (_seriesHistory.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No occurrences yet.',
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                else
                  ..._seriesHistory.map(
                    (occurrence) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        switch (occurrence.status) {
                          TaskStatus.completed => Icons.check_circle,
                          TaskStatus.skipped => Icons.skip_next,
                          TaskStatus.missed => Icons.error_outline,
                          TaskStatus.archived => Icons.archive_outlined,
                          _ => Icons.radio_button_unchecked,
                        },
                        size: 20,
                        color: switch (occurrence.status) {
                          TaskStatus.completed => scheme.primary,
                          TaskStatus.skipped => Colors.orange,
                          TaskStatus.missed => scheme.error,
                          _ => scheme.onSurfaceVariant,
                        },
                      ),
                      title: Text(
                        occurrence.title,
                        style: TextStyle(
                          fontWeight: occurrence.id == existing.id
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      subtitle: Text(
                        '${BsDateHelper.formatTaskDate(
                          occurrence.scheduledAt,
                          mode: widget.settings.dateDisplay,
                          use24Hour: widget.settings.use24HourClock,
                          nepali: nepali,
                        )} · ${occurrence.status.name}'
                        '${occurrence.id == existing.id ? ' · this occurrence' : ''}',
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check),
                label: Text(_saving ? 'Saving...' : 'Save Task'),
              ),
               if (scheme.brightness == Brightness.dark) const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(
    BuildContext context,
    String title, {
    List<Widget> trailing = const [],
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }
}

/// Keeps date formatting local to the editor without exposing another helper.
class DateFormatUtil {
  static String formatDate(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }
}
