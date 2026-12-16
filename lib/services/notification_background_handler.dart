import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:personal_todo/data/settings_repository.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/services/notification_action_processor.dart';
import 'package:personal_todo/services/notification_service.dart';
import 'package:personal_todo/services/warning_service.dart';

/// Entry point invoked by the OS when a notification action button is tapped
/// while the Flutter engine is not running in the foreground.
@pragma('vm:entry-point')
Future<void> notificationBackgroundHandler(NotificationResponse response) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();

    final actionId = response.actionId;
    if (actionId == null ||
        actionId.isEmpty ||
        actionId == NotificationService.actionTap) {
      return;
    }
    final notifications = NotificationService();
    await notifications.initForBackground();
    await NotificationActionProcessor.handle(
      actionId: actionId,
      taskId: response.payload,
      tasks: TaskRepository(),
      settingsRepo: SettingsRepository(),
      notifications: notifications,
    );
  } catch (e) {
    await WarningService.instance.logError(
      'NotificationBackground',
      'Background action failed',
      e,
    );
  }
}
