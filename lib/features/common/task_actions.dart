import 'package:flutter/material.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/features/common/bs_date_picker.dart';
import 'package:personal_todo/features/common/task_tile.dart';
import 'package:personal_todo/features/task_editor/task_editor_page.dart';
import 'package:personal_todo/services/notification_service.dart';

class TaskActions {
  static Future<void> toggleComplete({
    required BuildContext context,
    required TaskRepository tasks,
    required NotificationService notifications,
    required AppSettings settings,
    required Task task,
  }) async {
    if (task.isCompleted) {
      await tasks.markUpcoming(task.id);
      final updated = await tasks.getById(task.id);
      if (updated != null) {
        await notifications.scheduleTaskReminder(updated, settings: settings);
      }
    } else {
      await notifications.cancelTaskReminder(task.id);
      final next = await tasks.complete(task.id);
      if (next != null) {
        await notifications.scheduleTaskReminder(next, settings: settings);
      }
    }
  }

  static Future<void> delete({
    required TaskRepository tasks,
    required NotificationService notifications,
    required Task task,
  }) async {
    await notifications.cancelTaskReminder(task.id);
    await tasks.deleteTask(task.id);
  }

  /// Deletes a task for a swipe action and returns a restorable bundle of the
  /// task and its related rows so Undo does not silently lose data.
  static Future<TaskDeleteBundle?> deleteWithBundle({
    required TaskRepository tasks,
    required NotificationService notifications,
    required Task task,
  }) async {
    await notifications.cancelTaskReminder(task.id);
    return tasks.deleteTaskWithBackup(task.id);
  }

  /// Restores a task deleted with swipe and reschedules its reminder.
  static Future<void> undoDelete({
    required TaskRepository tasks,
    required NotificationService notifications,
    required AppSettings settings,
    required Task task,
    TaskDeleteBundle? bundle,
  }) async {
    if (bundle != null) {
      await tasks.restoreTaskBundle(bundle);
      final restored = await tasks.getById(task.id);
      if (restored != null && restored.isActive) {
        await notifications.scheduleTaskReminder(restored, settings: settings);
      }
      return;
    }
    await tasks.insertTask(task);
    if (task.isActive) {
      await notifications.scheduleTaskReminder(task, settings: settings);
    }
  }

  static Future<void> archive({
    required TaskRepository tasks,
    required NotificationService notifications,
    required Task task,
  }) async {
    await notifications.cancelTaskReminder(task.id);
    await tasks.archiveTask(task.id);
  }

  static Future<void> restore({
    required TaskRepository tasks,
    required NotificationService notifications,
    required AppSettings settings,
    required Task task,
  }) async {
    await tasks.restoreTask(task.id);
    final restored = await tasks.getById(task.id);
    if (restored != null) {
      await notifications.scheduleTaskReminder(restored, settings: settings);
    }
  }

  static Future<DateTime?> pickDateTime({
    required BuildContext context,
    required DateTime initial,
    required AppSettings settings,
    String? title,
  }) async {
    final date = await showBsDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      title: title ?? 'Select date',
      settings: settings,
    );
    if (date == null || !context.mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          alwaysUse24HourFormat: settings.use24HourClock,
        ),
        child: child!,
      ),
    );
    if (time == null) return null;
    return DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
  }

  static Future<void> openSheet({
    required BuildContext context,
    required TaskRepository tasks,
    required CategoryRepository categories,
    required NotificationService notifications,
    required AppSettings settings,
    required Task task,
    VoidCallback? onChanged,
  }) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(task.title),
                  subtitle: Text(
                    task.description.isEmpty
                        ? BsDateHelper.formatTaskDate(
                            task.scheduledAt,
                            mode: settings.dateDisplay,
                            use24Hour: settings.use24HourClock,
                          )
                        : task.description,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(task.isCompleted ? 'Mark upcoming' : 'Complete'),
                  onTap: () => Navigator.pop(context, 'complete'),
                ),
                ListTile(
                  leading: const Icon(Icons.snooze),
                  title: const Text('Snooze'),
                  onTap: () => Navigator.pop(context, 'snooze'),
                ),
                ListTile(
                  leading: const Icon(Icons.schedule),
                  title: const Text('Snooze until date & time'),
                  onTap: () => Navigator.pop(context, 'snooze_until'),
                ),
                ListTile(
                  leading: const Icon(Icons.skip_next),
                  title: const Text('Skip'),
                  onTap: () => Navigator.pop(context, 'skip'),
                ),
                ListTile(
                  leading: const Icon(Icons.event),
                  title: const Text('Reschedule'),
                  onTap: () => Navigator.pop(context, 'reschedule'),
                ),
                ListTile(
                  leading: const Icon(Icons.edit),
                  title: const Text('Edit'),
                  onTap: () => Navigator.pop(context, 'edit'),
                ),
                ListTile(
                  leading: const Icon(Icons.archive_outlined),
                  title: const Text('Archive'),
                  onTap: () => Navigator.pop(context, 'archive'),
                ),
                ListTile(
                  leading: Icon(Icons.delete, color: scheme.error),
                  title: Text('Delete', style: TextStyle(color: scheme.error)),
                  onTap: () => Navigator.pop(context, 'delete'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (action == null || !context.mounted) return;

    switch (action) {
      case 'complete':
        await toggleComplete(
          context: context,
          tasks: tasks,
          notifications: notifications,
          settings: settings,
          task: task,
        );
      case 'snooze':
        if (!context.mounted) return;
        final duration = await showSnoozeSheet(context, settings);
        if (duration == null) return;
        await notifications.cancelTaskReminder(task.id);
        final updated = await tasks.snooze(task.id, duration);
        if (updated != null) {
          await notifications.scheduleTaskReminder(
            updated,
            settings: settings,
          );
        }
      case 'snooze_until':
        if (!context.mounted) return;
        final when = await pickDateTime(
          context: context,
          initial: DateTime.now().add(const Duration(hours: 1)),
          settings: settings,
          title: 'Snooze until',
        );
        if (when == null) return;
        await notifications.cancelTaskReminder(task.id);
        final updated = await tasks.snoozeUntil(task.id, when);
        if (updated != null) {
          await notifications.scheduleTaskReminder(
            updated,
            settings: settings,
          );
        }
      case 'skip':
        await notifications.cancelTaskReminder(task.id);
        final next = await tasks.skip(task.id);
        if (next != null) {
          await notifications.scheduleTaskReminder(next, settings: settings);
        }
      case 'reschedule':
        if (!context.mounted) return;
        final when = await pickDateTime(
          context: context,
          initial: task.scheduledAt,
          settings: settings,
          title: 'Reschedule task',
        );
        if (when == null) return;
        await notifications.cancelTaskReminder(task.id);
        final updated = await tasks.reschedule(task.id, when);
        if (updated != null) {
          await notifications.scheduleTaskReminder(
            updated,
            settings: settings,
          );
        }
      case 'edit':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TaskEditorPage(
              tasks: tasks,
              categories: categories,
              notifications: notifications,
              settings: settings,
              existing: task,
            ),
          ),
        );
      case 'archive':
        await archive(
          tasks: tasks,
          notifications: notifications,
          task: task,
        );
      case 'delete':
        await delete(
          tasks: tasks,
          notifications: notifications,
          task: task,
        );
    }
    onChanged?.call();
  }
}
