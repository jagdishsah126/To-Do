import 'package:flutter/material.dart';
import 'package:nepali_utils/nepali_utils.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/features/common/task_actions.dart';
import 'package:personal_todo/features/common/task_tile.dart';
import 'package:personal_todo/features/task_editor/task_editor_page.dart';
import 'package:personal_todo/services/notification_service.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({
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
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late NepaliDateTime _month;
  NepaliDateTime? _selected;
  List<Task> _monthTasks = [];
  Map<String, Category> _categoryMap = {};
  bool _loading = true;
  final Map<String, TaskDeleteBundle> _deleteBundles = {};

  @override
  void initState() {
    super.initState();
    _month = NepaliDateTime.now();
    _selected = NepaliDateTime.now();
    _load();
  }

  Future<void> _load() async {
    final cats = await widget.categories.getAll();
    final first = NepaliDateTime(_month.year, _month.month, 1);
    final daysInMonth = BsDateHelper.daysInMonth(_month.year, _month.month);
    final startAd = first.toDateTime();
    final endAd = NepaliDateTime(_month.year, _month.month, daysInMonth)
        .toDateTime()
        .add(const Duration(days: 1));
    final tasks = await widget.tasks.getTasksBetween(startAd, endAd);
    if (!mounted) return;
    setState(() {
      _categoryMap = {for (final c in cats) c.id: c};
      _monthTasks = tasks;
      _loading = false;
    });
  }

  List<Task> get _selectedTasks {
    final selected = _selected;
    if (selected == null) return const [];
    final dayStart = selected.toDateTime();
    final dayEnd = dayStart.add(const Duration(days: 1));
    return _monthTasks
        .where(
          (t) =>
              !t.scheduledAt.isBefore(dayStart) &&
              t.scheduledAt.isBefore(dayEnd),
        )
        .toList();
  }

  Map<int, List<Task>> get _tasksByDay {
    final map = <int, List<Task>>{};
    for (final task in _monthTasks) {
      final bs = BsDateHelper.toBs(task.scheduledAt);
      if (bs.year == _month.year && bs.month == _month.month) {
        map.putIfAbsent(bs.day, () => []).add(task);
      }
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final nepali = widget.settings.language == AppLanguage.nepali;
    final first = NepaliDateTime(_month.year, _month.month, 1);
    final daysInMonth = BsDateHelper.daysInMonth(_month.year, _month.month);
    final weekStart = widget.settings.weekStartDay.clamp(1, 7);
    final blanks = (first.weekday - weekStart + 7) % 7;
    final weekdayHeaders = List.generate(
      7,
      (i) => ((weekStart - 1 + i) % 7) + 1,
    );
    final byDay = _tasksByDay;
    final selectedTasks = _selectedTasks;
    final today = BsDateHelper.toBs(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: Text(
          BsDateHelper.monthTitle(_month, nepali: nepali),
        ),
        actions: [
          IconButton(
            tooltip: 'Previous month',
            onPressed: () {
              setState(() {
                _month = NepaliDateTime(_month.year, _month.month - 1, 1);
              });
              _load();
            },
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Today',
            onPressed: () {
              setState(() {
                _month = NepaliDateTime.now();
                _selected = NepaliDateTime.now();
              });
              _load();
            },
            icon: const Icon(Icons.today),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: () {
              setState(() {
                _month = NepaliDateTime(_month.year, _month.month + 1, 1);
              });
              _load();
            },
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (final day in weekdayHeaders)
                  Expanded(
                    child: Center(
                      child: Text(
                        nepali
                            ? BsDateHelper.weekdayNepali[day - 1]
                            : BsDateHelper.weekdayShort[day - 1],
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(8),
              child: LinearProgressIndicator(),
            ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 0.95,
            ),
            itemCount: blanks + daysInMonth,
            itemBuilder: (context, index) {
              if (index < blanks) return const SizedBox.shrink();
              final day = index - blanks + 1;
              final dayTasks = byDay[day] ?? const <Task>[];
              final hasOverdue = dayTasks.any(
                (t) => t.isActive && t.scheduledAt.isBefore(DateTime.now()),
              );
              final hasHighPriority = dayTasks.any(
                (t) =>
                    t.isActive &&
                    (t.priority == TaskPriority.high ||
                        t.priority == TaskPriority.urgent),
              );
              final isSelected = _selected?.day == day &&
                  _selected?.month == _month.month &&
                  _selected?.year == _month.year;
              final isToday = today.year == _month.year &&
                  today.month == _month.month &&
                  today.day == day;
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  setState(() {
                    _selected =
                        NepaliDateTime(_month.year, _month.month, day);
                  });
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? scheme.primaryContainer
                        : isToday
                            ? scheme.secondaryContainer
                            : null,
                    borderRadius: BorderRadius.circular(8),
                    border: isToday
                        ? Border.all(color: scheme.primary)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight:
                              isSelected || isToday ? FontWeight.bold : null,
                        ),
                      ),
                      if (dayTasks.isNotEmpty)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (hasOverdue)
                              Container(
                                width: 5,
                                height: 5,
                                margin: const EdgeInsets.only(right: 2),
                                decoration: BoxDecoration(
                                  color: scheme.error,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            if (hasHighPriority)
                              Container(
                                width: 5,
                                height: 5,
                                margin: const EdgeInsets.only(right: 2),
                                decoration: const BoxDecoration(
                                  color: Colors.orange,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            Text(
                              '${dayTasks.length}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const Divider(),
          Expanded(
            child: selectedTasks.isEmpty
                ? Center(
                    child: Text(
                      'No tasks on this day.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(0, 4, 0, 88),
                    children: selectedTasks
                        .map(
                          (task) => TaskTile(
                            task: task,
                            settings: widget.settings,
                            category: task.categoryId == null
                                ? null
                                : _categoryMap[task.categoryId!],
                            onToggleComplete: () async {
                              await TaskActions.toggleComplete(
                                context: context,
                                tasks: widget.tasks,
                                notifications: widget.notifications,
                                settings: widget.settings,
                                task: task,
                              );
                              await _load();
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
                              await _load();
                              widget.onChanged();
                            },
                            onDelete: () async {
                              final bundle =
                                  await TaskActions.deleteWithBundle(
                                tasks: widget.tasks,
                                notifications: widget.notifications,
                                task: task,
                              );
                              if (bundle != null) {
                                _deleteBundles[task.id] = bundle;
                              }
                              await _load();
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
                              await _load();
                              widget.onChanged();
                            },
                          ),
                        )
                        .toList(),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final initial = (_selected ?? NepaliDateTime.now()).toDateTime();
          final ok = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => TaskEditorPage(
                tasks: widget.tasks,
                categories: widget.categories,
                notifications: widget.notifications,
                settings: widget.settings,
                initialDate: initial,
              ),
            ),
          );
          if (ok == true) {
            await _load();
            widget.onChanged();
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Task'),
      ),
    );
  }
}
