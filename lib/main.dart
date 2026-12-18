import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:personal_todo/app.dart';
import 'package:personal_todo/data/app_database.dart';
import 'package:personal_todo/data/backup_service.dart';
import 'package:personal_todo/data/settings_repository.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/services/notification_action_processor.dart';
import 'package:personal_todo/services/notification_service.dart';
import 'package:personal_todo/services/warning_service.dart';

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      debugPrint('Flutter error: ${details.exception}');
      debugPrint('${details.stack}');
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      debugPrint('Uncaught platform error: $error');
      debugPrint('$stack');
      WarningService.instance.logError('Platform', 'Uncaught error', error);
      return true;
    };

    try {
      await AppDatabase.instance.database;
    } catch (e, stack) {
      debugPrint('Database init failed: $e');
      debugPrint('Stack: $stack');
      runApp(const _ErrorApp(
        'Database initialization failed.\nPlease reinstall the app.',
      ));
      return;
    }

    final tasks = TaskRepository();
    final categories = CategoryRepository();
    final settingsRepo = SettingsRepository();
    final notifications = NotificationService();
    final backup = BackupService(
      tasks: tasks,
      categories: categories,
      settings: settingsRepo,
    );

    // Notification init is deferred until after first frame to avoid OEM
    // startup issues (some Vivo/Funtouch devices crash on early plugin init).

    try {
      final settings = await settingsRepo.load();
      try {
        await tasks.applyMissedPolicy(settings.missedPolicy);
        await tasks.applyCarryForward(settings.carryForwardPolicy);
      } catch (e) {
        await WarningService.instance
            .logError('AppInit', 'Policy apply failed', e);
      }

      // Notification scheduling is performed after first frame (below) so a
      // plugin/OEM notification issue can never block app launch.

      runApp(
        TodoApp(
          tasks: tasks,
          categories: categories,
          settingsRepo: settingsRepo,
          notifications: notifications,
          backup: backup,
          initialSettings: settings,
        ),
      );

      // Initialize notifications and request permission after the first frame
      // so the UI is visible even if a device/OEM plugin call misbehaves.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await notifications.init(
            actionHandler: (actionId, taskId) async {
              await NotificationActionProcessor.handle(
                actionId: actionId,
                taskId: taskId,
                tasks: tasks,
                settingsRepo: settingsRepo,
                notifications: notifications,
              );
            },
          );
        } catch (e) {
          debugPrint('Notification init failed: $e');
          await WarningService.instance
              .logError('Notification', 'Init failed', e);
          return;
        }

        try {
          await notifications.requestPermission();
        } catch (e) {
          debugPrint('Notification permission failed: $e');
          await WarningService.instance
              .logError('Notification', 'Permission request failed', e);
        }

        try {
          final pending = await tasks.getPendingReminders();
          final latestSettings = await settingsRepo.load();
          await notifications.rescheduleAll(pending, latestSettings);
          if (latestSettings.notificationsEnabled &&
              latestSettings.missedNotificationsEnabled) {
            final all = await tasks.getAll();
            final cutoff = DateTime.now().subtract(const Duration(hours: 24));
            for (final missed in all.where(
              (t) =>
                  t.status == TaskStatus.missed &&
                  t.scheduledAt.isAfter(cutoff),
            )) {
              await notifications.showMissedTaskNotification(missed);
            }
          }
        } catch (e) {
          await WarningService.instance
              .logError('Notification', 'Post-start reschedule failed', e);
        }
      });
    } catch (e, stack) {
      debugPrint('App init failed: $e');
      debugPrint('Stack: $stack');
      await WarningService.instance
          .logError('AppInit', 'App initialization failed', e);
      runApp(_ErrorApp('App initialization failed: $e'));
    }
  }, (error, stack) {
    debugPrint('Uncaught zone error: $error');
    debugPrint('$stack');
    WarningService.instance.logError('Zone', 'Uncaught zone error', error);
  });
}

class _ErrorApp extends StatelessWidget {
  const _ErrorApp(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  'Error',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () {
                    main();
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
