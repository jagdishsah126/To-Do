import 'package:flutter/material.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/services/notification_service.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.tasks,
    required this.notifications,
    required this.settings,
    this.onChanged,
  });

  final TaskRepository tasks;
  final NotificationService notifications;
  final AppSettings settings;
  final VoidCallback? onChanged;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<Task>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.tasks.getAll();
  }

  void _reload() {
    if (mounted) setState(_load);
    widget.onChanged?.call();
  }

  Future<void> _restore(Task task) async {
    await widget.notifications.cancelTaskReminder(task.id);
    final now = DateTime.now();
    // Historical occurrences are normally in the past. Reschedule them to a
    // near-future time so they do not immediately get marked missed again and
    // so their reminder can actually be scheduled.
    final when = task.scheduledAt.isAfter(now)
        ? task.scheduledAt
        : now.add(const Duration(hours: 1));
    await widget.tasks.reschedule(task.id, when);
    final restored = await widget.tasks.getById(task.id);
    if (restored != null) {
      await widget.notifications.scheduleTaskReminder(
        restored,
        settings: widget.settings,
      );
    }
    if (mounted) {
      final label = BsDateHelper.formatTaskDate(
        when,
        mode: widget.settings.dateDisplay,
        use24Hour: widget.settings.use24HourClock,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restored "${task.title}" for $label')),
      );
    }
    _reload();
  }

  Future<void> _delete(Task task) async {
    await widget.notifications.cancelTaskReminder(task.id);
    await widget.tasks.deleteTask(task.id);
    _reload();
  }

  Future<void> _clearHistory(List<Task> tasks) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all task history?'),
        content: const Text(
          'Completed, skipped and missed task occurrences will be removed. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete history'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    for (final task in tasks) {
      await widget.notifications.cancelTaskReminder(task.id);
      await widget.tasks.deleteTask(task.id);
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mode = widget.settings.dateDisplay;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Task History'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => setState(_load),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<Task>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final tasks = snapshot.data ?? [];
          final completed = tasks.where((t) => t.isCompleted).toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          final skipped = tasks
              .where((t) => t.status == TaskStatus.skipped)
              .toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          final missed = tasks
              .where((t) => t.status == TaskStatus.missed)
              .toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          final history = [...completed, ...skipped, ...missed];

          if (history.isEmpty) {
            return Center(
              child: Text(
                'No history yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${history.length} historical occurrence(s)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _clearHistory(history),
                      icon: const Icon(Icons.delete_sweep_outlined),
                      label: const Text('Clear history'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (completed.isNotEmpty) ...[
                      _sectionHeader(context, 'COMPLETED', scheme.primary),
                      ...completed.map(
                        (t) => _historyTile(
                          context,
                          t,
                          'Completed',
                          Icons.check_circle,
                          scheme.primary,
                          mode,
                        ),
                      ),
                    ],
                    if (skipped.isNotEmpty) ...[
                      _sectionHeader(context, 'SKIPPED', Colors.orange),
                      ...skipped.map(
                        (t) => _historyTile(
                          context,
                          t,
                          'Skipped',
                          Icons.skip_next,
                          Colors.orange,
                          mode,
                        ),
                      ),
                    ],
                    if (missed.isNotEmpty) ...[
                      _sectionHeader(context, 'MISSED', scheme.error),
                      ...missed.map(
                        (t) => _historyTile(
                          context,
                          t,
                          'Missed',
                          Icons.error_outline,
                          scheme.error,
                          mode,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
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

  Widget _historyTile(
    BuildContext context,
    Task task,
    String action,
    IconData icon,
    Color color,
    DateDisplayMode mode,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: Icon(icon, color: color, size: 20),
        title: Text(task.title),
        subtitle: Text(
          '${BsDateHelper.formatTaskDate(task.scheduledAt, mode: mode, withTime: true)}'
          '${task.isRecurring ? ' · recurring series' : ''} · $action\n'
          'Recorded ${BsDateHelper.formatTaskDate(task.updatedAt, mode: mode)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Restore to upcoming',
              icon: const Icon(Icons.restore),
              onPressed: () => _restore(task),
            ),
            IconButton(
              tooltip: 'Delete occurrence',
              icon: Icon(Icons.delete_outline, color: scheme.error),
              onPressed: () => _delete(task),
            ),
          ],
        ),
      ),
    );
  }
}
