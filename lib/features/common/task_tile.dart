import 'dart:async';

import 'package:flutter/material.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/domain/task_relation.dart';

class TaskTile extends StatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.settings,
    this.category,
    this.subtaskProgress,
    this.tagNames = const [],
    required this.onToggleComplete,
    required this.onOpen,
    required this.onDelete,
    this.onUndoDelete,
    this.selectionMode = false,
    this.selected = false,
    this.onSelectToggle,
    this.onLongPress,
  });

  final Task task;
  final AppSettings settings;
  final Category? category;
  final SubtaskProgress? subtaskProgress;
  final List<String> tagNames;
  final Future<void> Function() onToggleComplete;
  final VoidCallback onOpen;
  final Future<void> Function() onDelete;
  final Future<void> Function()? onUndoDelete;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onSelectToggle;
  final VoidCallback? onLongPress;

  @override
  State<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends State<TaskTile> {
  Timer? _timer;
  String _countdown = '';

  @override
  void initState() {
    super.initState();
    _countdown = _computeCountdown();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant TaskTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task.id != widget.task.id ||
        oldWidget.task.status != widget.task.status ||
        oldWidget.task.scheduledAt != widget.task.scheduledAt) {
      _countdown = _computeCountdown();
      _syncTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _syncTimer() {
    final shouldRun = widget.task.isActive && !widget.task.isCompleted;
    if (shouldRun) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        _updateCountdown();
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _updateCountdown() {
    if (!mounted) return;
    final next = _computeCountdown();
    if (next != _countdown) {
      setState(() => _countdown = next);
    }
    _syncTimer();
  }

  String _computeCountdown() {
    final task = widget.task;
    if (!task.isActive || task.isCompleted) return '';
    final now = DateTime.now();
    final diff = task.scheduledAt.difference(now);
    if (diff.isNegative) {
      final abs = -diff;
      if (abs.inDays > 0) {
        return 'Overdue ${abs.inDays}d ${abs.inHours % 24}h';
      } else if (abs.inHours > 0) {
        return 'Overdue ${abs.inHours}h ${abs.inMinutes % 60}m';
      } else {
        return 'Overdue ${abs.inMinutes}m';
      }
    } else if (diff.inDays > 0) {
      return '${diff.inDays}d ${diff.inHours % 24}h';
    } else if (diff.inHours > 0) {
      return '${diff.inHours}h ${diff.inMinutes % 60}m';
    } else if (diff.inMinutes > 0) {
      return '${diff.inMinutes}m ${diff.inSeconds % 60}s';
    } else {
      return '${diff.inSeconds}s';
    }
  }

  Color _countdownColor(ColorScheme scheme) {
    final task = widget.task;
    if (task.isCompleted) return scheme.onSurfaceVariant;
    final now = DateTime.now();
    final diff = task.scheduledAt.difference(now);
    if (diff.isNegative) return scheme.error;
    if (diff.inHours < 1) return const Color(0xFFFF6B35);
    if (diff.inHours < 3) return const Color(0xFFB8860B);
    return scheme.primary;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final task = widget.task;
    final nepali = widget.settings.language == AppLanguage.nepali;
    final dateLabel = BsDateHelper.formatTaskDate(
      task.scheduledAt,
      mode: widget.settings.dateDisplay,
      use24Hour: widget.settings.use24HourClock,
      nepali: nepali,
    );
    final subtitleParts = <String>[
      dateLabel,
      if (widget.category != null) widget.category!.name,
      if (task.recurrence.isRecurring) task.recurrence.type.label,
      if (task.status != TaskStatus.upcoming) task.status.name,
      task.priority.label,
    ];
    final countdownColor = _countdownColor(scheme);
    final progress = widget.subtaskProgress;
    final cardColor = widget.selectionMode && widget.selected
        ? scheme.primaryContainer
        : theme.cardTheme.color ?? scheme.surfaceContainer;
    final borderColor = widget.selectionMode && widget.selected
        ? scheme.primary
        : scheme.outlineVariant.withValues(alpha: 0.5);

    final tile = Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onLongPress: widget.onLongPress,
          onTap: widget.selectionMode
              ? (widget.onSelectToggle ?? widget.onOpen)
              : widget.onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.selectionMode)
                  Checkbox(
                    value: widget.selected,
                    onChanged: (_) => widget.onSelectToggle?.call(),
                  )
                else
                  Checkbox(
                    value: task.isCompleted,
                    onChanged: (_) => widget.onToggleComplete(),
                    activeColor: scheme.primary,
                    checkColor: scheme.onPrimary,
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 6),
                      Text(
                        task.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          decoration: task.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                          fontWeight: FontWeight.w600,
                          color: task.isCompleted
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (widget.tagNames.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: widget.tagNames
                              .take(4)
                              .map(
                                (name) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '#$name',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSecondaryContainer,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      if (progress != null && progress.total > 0) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.checklist,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${progress.done}/${progress.total} subtasks',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (_countdown.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: countdownColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: countdownColor.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.timer_outlined,
                                size: 13,
                                color: countdownColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _countdown,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: countdownColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.category != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, left: 8),
                    child: CircleAvatar(
                      radius: 8,
                      backgroundColor: Color(widget.category!.colorValue),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.selectionMode) return tile;

    return Dismissible(
      key: ValueKey(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: scheme.error.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.error.withValues(alpha: 0.3)),
        ),
        child: Icon(Icons.delete_outline, color: scheme.error),
      ),
      onDismissed: (_) async {
        final messenger = ScaffoldMessenger.of(context);
        await widget.onDelete();
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text('${task.title} deleted'),
            action: widget.onUndoDelete == null
                ? null
                : SnackBarAction(
                    label: 'Undo',
                    onPressed: () async {
                      await widget.onUndoDelete!();
                    },
                  ),
            duration: const Duration(seconds: 5),
          ),
        );
      },
      child: tile,
    );
  }
}

Future<Duration?> showSnoozeSheet(BuildContext context, AppSettings settings) {
  return showModalBottomSheet<Duration>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final theme = Theme.of(context);
      final options = settings.snoozeMinutes.isEmpty
          ? const [5, 10, 15, 30, 60]
          : settings.snoozeMinutes;
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  'Snooze',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ...options.map(
                (m) => ListTile(
                  leading: const Icon(Icons.snooze),
                  title: Text(m >= 60 ? '${m ~/ 60} hour(s)' : '$m minutes'),
                  onTap: () => Navigator.pop(context, Duration(minutes: m)),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.wb_sunny_outlined),
                title: const Text('Tomorrow morning (7:00)'),
                onTap: () {
                  final now = DateTime.now();
                  final tomorrow = DateTime(
                    now.year,
                    now.month,
                    now.day + 1,
                    7,
                  );
                  Navigator.pop(context, tomorrow.difference(now));
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
