import 'package:personal_todo/data/settings_repository.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/services/notification_service.dart';
import 'package:personal_todo/services/warning_service.dart';

/// Shared action processor for notification action buttons (foreground and
/// background isolate).
class NotificationActionProcessor {
  const NotificationActionProcessor._();

  static Future<void> handle({
    required String actionId,
    required String? taskId,
    required TaskRepository tasks,
    required SettingsRepository settingsRepo,
    required NotificationService notifications,
  }) async {
    if (taskId == null || taskId.isEmpty) return;
    final settings = await settingsRepo.load();
    try {
      switch (actionId) {
        case NotificationService.actionComplete:
          await notifications.cancelTaskReminder(taskId);
          final next = await tasks.complete(taskId);
          if (next != null) {
            await notifications.scheduleTaskReminder(next, settings: settings);
          }
        case NotificationService.actionSnooze:
          await notifications.cancelTaskReminder(taskId);
          final minutes = settings.snoozeMinutes.isNotEmpty
              ? settings.snoozeMinutes.first
              : 10;
          final snoozed = await tasks.snooze(
            taskId,
            Duration(minutes: minutes),
          );
          if (snoozed != null) {
            await notifications.scheduleTaskReminder(
              snoozed,
              settings: settings,
            );
          }
        case NotificationService.actionSkip:
          await notifications.cancelTaskReminder(taskId);
          final next = await tasks.skip(taskId);
          if (next != null) {
            await notifications.scheduleTaskReminder(next, settings: settings);
          }
        default:
          break;
      }
    } catch (e) {
      await WarningService.instance.logError(
        'NotificationAction',
        'Action "$actionId" failed for task $taskId',
        e,
      );
    }
  }
}
