import 'package:flutter/material.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/services/notification_service.dart';

class ArchivePage extends StatefulWidget {
  const ArchivePage({
    super.key,
    required this.tasks,
    required this.notifications,
    this.settings,
    this.onChanged,
  });

  final TaskRepository tasks;
  final NotificationService notifications;
  final AppSettings? settings;
  final VoidCallback? onChanged;

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  late Future<List<Task>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.tasks.getArchived();
  }

  Future<void> _restore(Task task) async {
    final now = DateTime.now();
    if (task.scheduledAt.isAfter(now)) {
      await widget.tasks.restoreTask(task.id);
    } else {
      // Archived tasks are often old. Restoring to a past date would make
      // them immediately missed/overdue with no reminder, so move them to a
      // near-future time instead.
      await widget.tasks.reschedule(task.id, now.add(const Duration(hours: 1)));
    }
    final restored = await widget.tasks.getById(task.id);
    if (restored != null) {
      await widget.notifications.scheduleTaskReminder(
        restored,
        settings: widget.settings,
      );
    }
    widget.onChanged?.call();
    if (mounted) setState(_load);
  }

  Future<void> _permanentDelete(Task task) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete permanently?'),
        content: Text('"${task.title}" will be removed forever.'),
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
    await widget.notifications.cancelTaskReminder(task.id);
    await widget.tasks.deleteTask(task.id);
    widget.onChanged?.call();
    if (mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mode = widget.settings?.dateDisplay ?? DateDisplayMode.bsOnly;
    return Scaffold(
      appBar: AppBar(title: const Text('Archived Tasks')),
      body: FutureBuilder<List<Task>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final archived = snapshot.data ?? [];
          if (archived.isEmpty) {
            return Center(
              child: Text(
                'No archived tasks.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: archived.length,
            itemBuilder: (context, index) {
              final task = archived[index];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: Icon(
                    Icons.archive_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(task.title),
                  subtitle: Text(
                    BsDateHelper.formatTaskDate(
                      task.scheduledAt,
                      mode: mode,
                      withTime: false,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => _restore(task),
                        child: const Text('Restore'),
                      ),
                      IconButton(
                        tooltip: 'Delete permanently',
                        icon: Icon(Icons.delete_outline, color: scheme.error),
                        onPressed: () => _permanentDelete(task),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
