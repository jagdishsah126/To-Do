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
    final now = NepaliDateTime.now();
    _month = NepaliDateTime(now.year, now.month, 1);
    _selected = NepaliDateTime(now.year, now.month, now.day);
    _load();
  }

  NepaliDateTime _monthStart(int year, int monthOffset) {
    // Normalize month/year offsets safely (Nepali months are 1-12).
    final totalMonths = (year * 12) + (monthOffset - 1);
    final normalizedYear = totalMonths ~/ 12;
    final normalizedMonth = (totalMonths % 12) + 1;
    return NepaliDateTime(normalizedYear, normalizedMonth, 1);
  }

  NepaliDateTime _clampedSelected(
    NepaliDateTime month,
    NepaliDateTime? current,
  ) {
    final maxDay = BsDateHelper.daysInMonth(month.year, month.month);
    final day = (current?.day ?? 1).clamp(1, maxDay);
    return NepaliDateTime(month.year, month.month, day);
  }

  void _goToMonth(int delta) {
    final nextMonth = _monthStart(_month.year, _month.month + delta);
    setState(() {
      _month = nextMonth;
      _selected = _clampedSelected(nextMonth, _selected);
      _monthTasks = [];
      _loading = true;
    });
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() => _loading = true);
    }
    final cats = await widget.categories.getAll();
    final first = NepaliDateTime(_month.year, _month.month, 1);
    final daysInMonth = BsDateHelper.daysInMonth(_month.year, _month.month);
    final startAdDate = first.toDateTime();
    final startAd = DateTime(startAdDate.year, startAdDate.month, startAdDate.day);
    final lastDayAd = NepaliDateTime(_month.year, _month.month, daysInMonth)
        .toDateTime();
    final endAd = DateTime(lastDayAd.year, lastDayAd.month, lastDayAd.day)
        .add(const Duration(days: 1));
    final tasks = await widget.tasks.getTasksBetween(startAd, endAd);
    if (!mounted) return;
    setState(() {
      _categoryMap = {for (final c in cats) c.id: c};
      _monthTasks = tasks.where((t) => t.status != TaskStatus.archived).toList();
      _loading = false;
    });
  }

  List<Task> get _selectedTasks {
    final selected = _selected;
    if (selected == null) return const [];
    final selectedAd = selected.toDateTime();
    final dayStart = DateTime(selectedAd.year, selectedAd.month, selectedAd.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final tasks = _monthTasks
        .where(
          (t) =>
              !t.scheduledAt.isBefore(dayStart) &&
              t.scheduledAt.isBefore(dayEnd),
        )
        .toList();
    tasks.sort((a, b) {
      final byTime = a.scheduledAt.compareTo(b.scheduledAt);
      if (byTime != 0) return byTime;
      return a.createdAt.compareTo(b.createdAt);
    });
    return tasks;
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
            onPressed: () => _goToMonth(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: 'Today',
            onPressed: () {
              final now = NepaliDateTime.now();
              final todayMonth = NepaliDateTime(now.year, now.month, 1);
              setState(() {
                _month = todayMonth;
                _selected = NepaliDateTime(now.year, now.month, now.day);
                _monthTasks = [];
                _loading = true;
              });
              _load();
            },
            icon: const Icon(Icons.today),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: () => _goToMonth(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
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
          ),
          if (_loading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: LinearProgressIndicator(),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.all(8),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 0.95,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (index < blanks) return const SizedBox.shrink();
                  final day = index - blanks + 1;
                  final dayTasks = byDay[day] ?? const <Task>[];
                  final hasOverdue = dayTasks.any(
                    (t) =>
                        t.isActive && t.scheduledAt.isBefore(DateTime.now()),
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
                            : isSelected
                                ? Border.all(
                                    color:
                                        scheme.primary.withValues(alpha: 0.4),
                                  )
                                : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$day',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: isSelected || isToday
                                  ? FontWeight.bold
                                  : null,
                              color: isSelected
                                  ? scheme.onPrimaryContainer
                                  : null,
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
                childCount: blanks + daysInMonth,
              ),
            ),
          ),
          const SliverToBoxAdapter(child: Divider()),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _selected == null
                          ? 'Select a day'
                          : BsDateHelper.formatTaskDate(
                              _selected!.toDateTime(),
                              mode: widget.settings.dateDisplay,
                              withTime: false,
                              nepali: nepali,
                            ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${selectedTasks.length} task${selectedTasks.length == 1 ? '' : 's'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (selectedTasks.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    'No tasks on this day.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final task = selectedTasks[index];
                  return TaskTile(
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
                      final bundle = await TaskActions.deleteWithBundle(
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
                  );
                },
                childCount: selectedTasks.length,
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 88)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final selected = _selected ?? NepaliDateTime.now();
          final selectedAd = selected.toDateTime();
          final now = DateTime.now();
          final initial = DateTime(
            selectedAd.year,
            selectedAd.month,
            selectedAd.day,
            now.hour,
            now.minute,
          );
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
