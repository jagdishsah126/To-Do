import 'package:flutter/material.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_filter.dart';
import 'package:personal_todo/domain/task_relation.dart';
import 'package:personal_todo/features/common/task_actions.dart';
import 'package:personal_todo/features/common/task_filter_sheet.dart';
import 'package:personal_todo/features/common/task_tile.dart';
import 'package:personal_todo/features/quick_add/quick_add_dialog.dart';
import 'package:personal_todo/features/task_editor/task_editor_page.dart';
import 'package:personal_todo/services/notification_service.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({
    super.key,
    required this.tasks,
    required this.categories,
    required this.notifications,
    required this.settings,
    required this.onChanged,
    this.onOpenSearch,
    this.onOpenSettings,
  });

  final TaskRepository tasks;
  final CategoryRepository categories;
  final NotificationService notifications;
  final AppSettings settings;
  final VoidCallback onChanged;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenSettings;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  final _tagRepo = TagRepository();
  final _subtaskRepo = SubtaskRepository();
  final _tagNamesRepo = TagRepository();

  bool _loading = true;
  List<Task> _tasks = [];
  List<Category> _categories = [];
  List<Tag> _tags = [];
  Map<String, Category> _categoryMap = {};
  Map<String, SubtaskProgress> _progress = {};
  Map<String, List<String>> _tagNames = {};
  Map<String, Set<String>> _tagIds = {};
  TaskFilter _filter = const TaskFilter();
  bool _selecting = false;
  final Set<String> _selectedIds = {};
  final Map<String, TaskDeleteBundle> _deleteBundles = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    if (mounted) setState(() => _loading = true);
    final changedMissed = await widget.tasks.applyMissedPolicy(
      widget.settings.missedPolicy,
    );
    final changedCarry = await widget.tasks.applyCarryForward(
      widget.settings.carryForwardPolicy,
    );
    if (changedMissed.isNotEmpty || changedCarry.isNotEmpty) {
      final pending = await widget.tasks.getPendingReminders();
      await widget.notifications.rescheduleAll(pending, widget.settings);
    }
    final results = await Future.wait<Object>([
      widget.tasks.getTodayViewTasks(),
      widget.categories.getAll(),
      _tagRepo.getAll(),
      _subtaskRepo.getProgressMap(),
      _tagNamesRepo.getNamesByTask(),
      _tagNamesRepo.getTagIdsByTask(),
    ]);
    if (!mounted) return;
    final categories = results[1] as List<Category>;
    setState(() {
      _tasks = results[0] as List<Task>;
      _categories = categories;
      _tags = results[2] as List<Tag>;
      _categoryMap = {for (final c in categories) c.id: c};
      _progress = results[3] as Map<String, SubtaskProgress>;
      _tagNames = results[4] as Map<String, List<String>>;
      _tagIds = results[5] as Map<String, Set<String>>;
      _loading = false;
    });
  }

  List<Task> get _visibleTasks =>
      _filter.apply(_tasks, taskTagIds: _tagIds);

  bool get _backupDue {
    if (!widget.settings.backupReminderEnabled) return false;
    final last = widget.settings.lastBackupTimestamp;
    if (last == null) return _tasks.isNotEmpty;
    return DateTime.now().difference(last).inDays >= 7;
  }

  Future<void> _add() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TaskEditorPage(
          tasks: widget.tasks,
          categories: widget.categories,
          notifications: widget.notifications,
          settings: widget.settings,
        ),
      ),
    );
    if (ok == true) {
      await _reload();
      widget.onChanged();
    }
  }

  Future<void> _quickAdd() async {
    await showQuickAddDialog(
      context: context,
      tasks: widget.tasks,
      notifications: widget.notifications,
      settings: widget.settings,
      onChanged: () {
        _reload();
        widget.onChanged();
      },
    );
  }

  Future<void> _openFilter() async {
    final result = await showTaskFilterSheet(
      context: context,
      current: _filter,
      categories: _categories,
      tags: _tags,
    );
    if (result != null) setState(() => _filter = result);
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _selecting = false;
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _enterSelection(String id) {
    setState(() {
      _selecting = true;
      _selectedIds.add(id);
    });
  }

  Future<void> _bulkAction() async {
    if (_selectedIds.isEmpty) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text('${_selectedIds.length} task(s) selected'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.done_all),
                title: const Text('Complete'),
                onTap: () => Navigator.pop(context, 'complete'),
              ),
              ListTile(
                leading: const Icon(Icons.skip_next),
                title: const Text('Skip'),
                onTap: () => Navigator.pop(context, 'skip'),
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('Archive'),
                onTap: () => Navigator.pop(context, 'archive'),
              ),
              ListTile(
                leading: const Icon(Icons.event),
                title: const Text('Reschedule'),
                onTap: () => Navigator.pop(context, 'reschedule'),
              ),
              ListTile(
                leading: const Icon(Icons.category_outlined),
                title: const Text('Change category'),
                onTap: () => Navigator.pop(context, 'category'),
              ),
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Change priority'),
                onTap: () => Navigator.pop(context, 'priority'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;
    final selected =
        _tasks.where((t) => _selectedIds.contains(t.id)).toList();

    try {
      switch (action) {
        case 'complete':
          for (final task in selected) {
            if (task.isCompleted) continue;
            await widget.notifications.cancelTaskReminder(task.id);
            final next = await widget.tasks.complete(task.id);
            if (next != null) {
              await widget.notifications.scheduleTaskReminder(
                next,
                settings: widget.settings,
              );
            }
          }
        case 'skip':
          for (final task in selected) {
            if (task.status == TaskStatus.skipped ||
                task.isCompleted) {
              continue;
            }
            await widget.notifications.cancelTaskReminder(task.id);
            final next = await widget.tasks.skip(task.id);
            if (next != null) {
              await widget.notifications.scheduleTaskReminder(
                next,
                settings: widget.settings,
              );
            }
          }
        case 'archive':
          for (final task in selected) {
            await TaskActions.archive(
              tasks: widget.tasks,
              notifications: widget.notifications,
              task: task,
            );
          }
        case 'delete':
          if (!mounted) return;
          final ok = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text('Delete ${selected.length} task(s)?'),
              content: const Text('This cannot be undone.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete'),
                ),
              ],
            ),
          );
          if (ok != true) return;
          for (final task in selected) {
            await TaskActions.delete(
              tasks: widget.tasks,
              notifications: widget.notifications,
              task: task,
            );
          }
        case 'category':
          if (!mounted) return;
          final categoryId = await showDialog<String>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Change category'),
              children: [
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, ''),
                  child: const Text('None'),
                ),
                ..._categories.map(
                  (c) => SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, c.id),
                    child: Text(c.name),
                  ),
                ),
              ],
            ),
          );
          if (categoryId == null) return;
          for (final task in selected) {
            await widget.tasks.updateTask(
              task.copyWith(
                categoryId: categoryId.isEmpty ? null : categoryId,
                clearCategory: categoryId.isEmpty,
              ),
            );
          }
        case 'priority':
          if (!mounted) return;
          final priority = await showDialog<TaskPriority>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Change priority'),
              children: TaskPriority.values
                  .map(
                    (p) => SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, p),
                      child: Text(p.label),
                    ),
                  )
                  .toList(),
            ),
          );
          if (priority == null) return;
          for (final task in selected) {
            await widget.tasks.updateTask(
              task.copyWith(priority: priority),
            );
          }
        case 'reschedule':
          if (!mounted) return;
          final when = await TaskActions.pickDateTime(
            context: context,
            initial: DateTime.now().add(const Duration(hours: 1)),
            settings: widget.settings,
            title: 'Reschedule ${selected.length} task(s)',
          );
          if (when == null) return;
          for (final task in selected) {
            await widget.notifications.cancelTaskReminder(task.id);
            final updated = await widget.tasks.reschedule(task.id, when);
            if (updated != null) {
              await widget.notifications.scheduleTaskReminder(
                updated,
                settings: widget.settings,
              );
            }
          }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bulk action failed: $e')),
        );
      }
    }
    if (!mounted) return;
    setState(() {
      _selecting = false;
      _selectedIds.clear();
    });
    await _reload();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final nepali = widget.settings.language == AppLanguage.nepali;
    final label = BsDateHelper.formatTaskDate(
      DateTime.now(),
      mode: widget.settings.dateDisplay,
      withTime: false,
      use24Hour: widget.settings.use24HourClock,
      nepali: nepali,
    );
    final visible = _visibleTasks;
    final now = DateTime.now();
    final overdue = visible
        .where((t) => t.isActive && t.scheduledAt.isBefore(now))
        .toList();
    final remaining = visible
        .where((t) => t.isActive && !t.scheduledAt.isBefore(now))
        .toList();
    final done = visible.where((t) => t.isCompleted).toList();
    final other = visible
        .where(
          (t) => !t.isActive && !t.isCompleted,
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: _selecting
            ? Text('${_selectedIds.length} selected')
            : Text(nepali ? 'आज' : 'Today'),
        leading: _selecting
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  _selecting = false;
                  _selectedIds.clear();
                }),
              )
            : null,
        actions: _selecting
            ? [
                IconButton(
                  tooltip: 'Select all',
                  icon: const Icon(Icons.select_all),
                  onPressed: () => setState(() {
                    _selectedIds.addAll(visible.map((t) => t.id));
                  }),
                ),
                IconButton(
                  tooltip: 'Bulk actions',
                  icon: const Icon(Icons.more_vert),
                  onPressed: _bulkAction,
                ),
              ]
            : [
                IconButton(
                  tooltip: 'Quick add',
                  onPressed: _quickAdd,
                  icon: const Icon(Icons.bolt),
                ),
                if (widget.onOpenSearch != null)
                  IconButton(
                    tooltip: 'Search',
                    onPressed: widget.onOpenSearch,
                    icon: const Icon(Icons.search),
                  ),
                IconButton(
                  tooltip: 'Filter and sort',
                  onPressed: _openFilter,
                  icon: Badge(
                    isLabelVisible: _filter.hasFilters,
                    label: Text('${_filter.activeFilterCount}'),
                    child: const Icon(Icons.filter_list),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              label,
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (_backupDue)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Material(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.backup_outlined,
                    color: scheme.onTertiaryContainer,
                  ),
                  title: Text(
                    "You haven't backed up recently.",
                    style: TextStyle(color: scheme.onTertiaryContainer),
                  ),
                  trailing: TextButton(
                    onPressed: widget.onOpenSettings,
                    child: const Text('Backup'),
                  ),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _reload,
                    child: visible.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 120),
                              Center(
                                child: Text(
                                  _filter.hasFilters
                                      ? 'No tasks match the current filters.'
                                      : (nepali
                                          ? 'आजका लागि कुनै कार्य छैन।'
                                          : 'No tasks for today.'),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(0, 0, 0, 96),
                            children: [
                              if (overdue.isNotEmpty) ...[
                                _sectionHeader(
                                  context,
                                  nepali ? 'ढिला भएका' : 'OVERDUE',
                                  scheme.error,
                                ),
                                ...overdue.map(_tile),
                                const SizedBox(height: 12),
                              ],
                              if (remaining.isNotEmpty) ...[
                                _sectionHeader(
                                  context,
                                  nepali ? 'आज' : 'TODAY',
                                  scheme.primary,
                                ),
                                ...remaining.map(_tile),
                                const SizedBox(height: 12),
                              ],
                              if (done.isNotEmpty) ...[
                                _sectionHeader(
                                  context,
                                  nepali ? 'सम्पन्न' : 'COMPLETED',
                                  scheme.onSurfaceVariant,
                                ),
                                ...done.map(_tile),
                                const SizedBox(height: 12),
                              ],
                              if (other.isNotEmpty) ...[
                                _sectionHeader(
                                  context,
                                  'OTHER',
                                  scheme.onSurfaceVariant,
                                ),
                                ...other.map(_tile),
                              ],
                            ],
                          ),
                  ),
          ),
        ],
      ),
      floatingActionButton: _selecting
          ? FloatingActionButton.extended(
              onPressed: _bulkAction,
              icon: const Icon(Icons.checklist),
              label: Text('Actions (${_selectedIds.length})'),
            )
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: Text(nepali ? 'कार्य थप्नुहोस्' : 'Add Task'),
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }

  Widget _sectionHeader(BuildContext context, String title, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
              letterSpacing: 1.2,
            ),
      ),
    );
  }

  Widget _tile(Task task) {
    final selected = _selectedIds.contains(task.id);
    return TaskTile(
      task: task,
      settings: widget.settings,
      category:
          task.categoryId == null ? null : _categoryMap[task.categoryId!],
      subtaskProgress: _progress[task.id],
      tagNames: _tagNames[task.id] ?? const [],
      selectionMode: _selecting,
      selected: selected,
      onSelectToggle: () => _toggleSelection(task.id),
      onLongPress: _selecting ? null : () => _enterSelection(task.id),
      onToggleComplete: () async {
        await TaskActions.toggleComplete(
          context: context,
          tasks: widget.tasks,
          notifications: widget.notifications,
          settings: widget.settings,
          task: task,
        );
        await _reload();
        widget.onChanged();
      },
      onOpen: () async {
        await TaskActions.openSheet(
          context: context,
          tasks: widget.tasks,
          categories: widget.categories,
          notifications: widget.notifications,
          settings: widget.settings,
          task: task,
        );
        await _reload();
        widget.onChanged();
      },
      onDelete: () async {
        final bundle = await TaskActions.deleteWithBundle(
          tasks: widget.tasks,
          notifications: widget.notifications,
          task: task,
        );
        if (bundle != null) _deleteBundles[task.id] = bundle;
        await _reload();
        widget.onChanged();
      },
      onUndoDelete: () async {
        await TaskActions.undoDelete(
          tasks: widget.tasks,
          notifications: widget.notifications,
          settings: widget.settings,
          task: task,
          bundle: _deleteBundles.remove(task.id),
        );
        await _reload();
        widget.onChanged();
      },
    );
  }
}
