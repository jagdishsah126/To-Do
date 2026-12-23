import 'package:flutter/material.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/tag.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_filter.dart';
import 'package:personal_todo/domain/task_relation.dart';
import 'package:personal_todo/features/common/task_actions.dart';
import 'package:personal_todo/features/common/task_filter_sheet.dart';
import 'package:personal_todo/features/common/task_tile.dart';
import 'package:personal_todo/features/task_editor/task_editor_page.dart';
import 'package:personal_todo/services/notification_service.dart';

class UpcomingPage extends StatefulWidget {
  const UpcomingPage({
    super.key,
    required this.tasks,
    required this.categories,
    required this.notifications,
    required this.settings,
    required this.onChanged,
  });

  final TaskRepository tasks;
  final CategoryRepository categories;
  final NotificationService notifications;
  final AppSettings settings;
  final VoidCallback onChanged;

  @override
  State<UpcomingPage> createState() => _UpcomingPageState();
}

class _UpcomingRange {
  const _UpcomingRange(this.days, this.label);
  final int days;
  final String label;
}

const _ranges = [
  _UpcomingRange(1, 'Tomorrow'),
  _UpcomingRange(7, 'Next 7 days'),
  _UpcomingRange(30, 'Next 30 days'),
  _UpcomingRange(365, 'Next year'),
];

class _UpcomingPageState extends State<UpcomingPage> {
  int _days = 7;
  bool _loading = true;
  List<Task> _allTasks = [];
  List<Category> _categories = [];
  List<Tag> _tags = [];
  Map<String, Category> _categoryMap = {};
  Map<String, SubtaskProgress> _progress = {};
  Map<String, List<String>> _tagNames = {};
  Map<String, Set<String>> _tagIds = {};
  TaskFilter _filter = const TaskFilter();
  final _tagRepo = TagRepository();
  final Map<String, TaskDeleteBundle> _deleteBundles = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    if (mounted) setState(() => _loading = true);
    final results = await Future.wait<Object>([
      widget.tasks.getUpcoming(days: _days),
      widget.categories.getAll(),
      _tagRepo.getAll(),
      SubtaskRepository().getProgressMap(),
      _tagRepo.getNamesByTask(),
      _tagRepo.getTagIdsByTask(),
    ]);
    if (!mounted) return;
    final cats = results[1] as List<Category>;
    setState(() {
      _allTasks = results[0] as List<Task>;
      _categories = cats;
      _tags = results[2] as List<Tag>;
      _categoryMap = {for (final c in cats) c.id: c};
      _progress = results[3] as Map<String, SubtaskProgress>;
      _tagNames = results[4] as Map<String, List<String>>;
      _tagIds = results[5] as Map<String, Set<String>>;
      _loading = false;
    });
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tasks = _filter.apply(_allTasks, taskTagIds: _tagIds);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Upcoming'),
        actions: [
          IconButton(
            tooltip: 'Filter and sort',
            onPressed: _openFilter,
            icon: Badge(
              isLabelVisible: _filter.hasFilters,
              label: Text('${_filter.activeFilterCount}'),
              child: const Icon(Icons.filter_list),
            ),
          ),
          PopupMenuButton<int>(
            icon: const Icon(Icons.date_range),
            tooltip: 'Date range',
            onSelected: (v) {
              setState(() => _days = v);
              _reload();
            },
            itemBuilder: (_) => _ranges
                .map(
                  (r) => PopupMenuItem(
                    value: r.days,
                    child: Row(
                      children: [
                        if (r.days == _days) const Icon(Icons.check, size: 18),
                        if (r.days == _days) const SizedBox(width: 6),
                        Text(r.label),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : tasks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _filter.hasFilters
                          ? 'No upcoming tasks match the filters.'
                          : 'No upcoming tasks.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(0, 8, 0, 88),
                    children: [
                      for (final task in tasks)
                        TaskTile(
                          task: task,
                          settings: widget.settings,
                          category: task.categoryId == null
                              ? null
                              : _categoryMap[task.categoryId!],
                          subtaskProgress: _progress[task.id],
                          tagNames: _tagNames[task.id] ?? const [],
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
                            if (bundle != null) {
                              _deleteBundles[task.id] = bundle;
                            }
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
                        ),
                    ],
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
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
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Task'),
      ),
    );
  }
}
