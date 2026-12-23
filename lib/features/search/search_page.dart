import 'dart:async';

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
import 'package:personal_todo/services/notification_service.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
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
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  final _tagRepo = TagRepository();

  List<Task> _rawResults = [];
  List<Category> _categories = [];
  List<Tag> _tags = [];
  Map<String, Category> _categoryMap = {};
  Map<String, Set<String>> _tagIds = {};
  Map<String, List<String>> _tagNames = {};
  Map<String, SubtaskProgress> _progress = {};
  TaskFilter _filter = const TaskFilter();
  bool _loading = true;
  final Map<String, TaskDeleteBundle> _deleteBundles = {};
  Timer? _debounce;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadMeta().then((_) {
      if (mounted) _search(_controller.text);
    });
  }

  Future<void> _loadMeta() async {
    final results = await Future.wait<Object>([
      widget.categories.getAll(),
      _tagRepo.getAll(),
      _tagRepo.getTagIdsByTask(),
      _tagRepo.getNamesByTask(),
      SubtaskRepository().getProgressMap(),
    ]);
    if (!mounted) return;
    final cats = results[0] as List<Category>;
    setState(() {
      _categories = cats;
      _tags = results[1] as List<Tag>;
      _categoryMap = {for (final c in cats) c.id: c};
      _tagIds = results[2] as Map<String, Set<String>>;
      _tagNames = results[3] as Map<String, List<String>>;
      _progress = results[4] as Map<String, SubtaskProgress>;
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String q) {
    // Rebuild immediately so the clear button appears/disappears.
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (mounted) _search(q);
    });
  }

  Future<void> _search(String q) async {
    final generation = ++_searchGeneration;
    if (mounted) setState(() => _loading = true);
    List<Task> results;
    if (q.trim().isEmpty) {
      results = await widget.tasks.getAll();
    } else {
      results = await widget.tasks.search(q);
    }
    // Ignore stale responses from older queries.
    if (!mounted || generation != _searchGeneration) return;
    setState(() {
      _rawResults = results;
      _loading = false;
    });
  }

  List<Task> get _visibleResults =>
      _filter.apply(_rawResults, taskTagIds: _tagIds);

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
    final results = _visibleResults;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: false,
          decoration: InputDecoration(
            hintText: 'Search tasks, tags, notes...',
            border: InputBorder.none,
            filled: false,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _debounce?.cancel();
                      _controller.clear();
                      _search('');
                    },
                  ),
          ),
          onChanged: _onQueryChanged,
        ),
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
        ],
      ),
      body: Column(
        children: [
          if (!_loading)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: [
                  Text(
                    '${results.length} result(s)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (_filter.hasFilters)
                    TextButton(
                      onPressed: () =>
                          setState(() => _filter = const TaskFilter()),
                      child: const Text('Clear filters'),
                    ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : results.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No matching tasks.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
                        itemCount: results.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 0),
                        itemBuilder: (context, index) {
                          final task = results[index];
                          return TaskTile(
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
                              await _search(_controller.text);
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
                              if (!mounted) return;
                              await _loadMeta();
                              await _search(_controller.text);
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
                              await _search(_controller.text);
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
                              await _search(_controller.text);
                              widget.onChanged();
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
