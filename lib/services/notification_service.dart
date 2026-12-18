import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/task.dart';
import 'package:personal_todo/services/notification_background_handler.dart';
import 'package:personal_todo/services/reminder_policy.dart';
import 'package:personal_todo/services/warning_service.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

typedef NotificationActionHandler = Future<void> Function(
  String actionId,
  String? taskId,
);

class NotificationService {
  NotificationService();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'task_reminders_lockscreen';
  static const _channelName = 'Task reminders';
  static const _channelDescription =
      'Reminders for scheduled tasks (shown on lock screen)';

  static const actionTap = 'tap';
  static const actionComplete = 'complete';
  static const actionSnooze = 'snooze';
  static const actionSkip = 'skip';

  bool _ready = false;
  NotificationActionHandler? onAction;

  Future<void> init({NotificationActionHandler? actionHandler}) async {
    onAction = actionHandler;
    await _prepareTimezone();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) async {
        await onAction?.call(response.actionId ?? actionTap, response.payload);
      },
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
    );

    await _createChannel();
    _ready = true;
  }

  /// Minimal initialization used by the background notification action
  /// isolate (which has no access to the foreground callback closure).
  Future<void> initForBackground() async {
    if (_ready) return;
    await _prepareTimezone();
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);
    await _plugin.initialize(
      initSettings,
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
    );
    await _createChannel();
    _ready = true;
  }

  Future<void> _prepareTimezone() async {
    tzdata.initializeTimeZones();
    await _configureLocalTimezone();
  }

  Future<void> _createChannel() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      ),
    );
  }

  Future<void> _configureLocalTimezone() async {
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (e) {
      tz.setLocalLocation(tz.getLocation('Asia/Kathmandu'));
      await WarningService.instance.logWarning(
        'Notification',
        'Failed to get local timezone, using Asia/Kathmandu',
        e,
      );
    }
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    if (!Platform.isAndroid) return true;

    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final notificationsEnabled =
          await android?.requestNotificationsPermission() ?? false;
      // Exact-alarm permission is requested separately from Settings because
      // it may navigate to system settings and is disruptive at startup.
      return notificationsEnabled;
    } catch (e) {
      await WarningService.instance.logError(
        'Notification',
        'Permission request failed',
        e,
      );
      return false;
    }
  }

  Future<bool> areNotificationsEnabled() async {
    if (!_ready) return false;
    if (!Platform.isAndroid) return true;

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? false;
  }

  Future<bool> canScheduleExactNotifications() async {
    if (!_ready) return false;
    if (!Platform.isAndroid) return true;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    try {
      return await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestExactAlarmPermission() async {
    if (!_ready || !Platform.isAndroid) return;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestExactAlarmsPermission();
  }

  AndroidScheduleMode get _scheduleMode => _exactAllowed
      ? AndroidScheduleMode.exactAllowWhileIdle
      : AndroidScheduleMode.inexactAllowWhileIdle;

  bool _exactAllowed = true;

  Future<void> _refreshExactAllowed() async {
    _exactAllowed = await canScheduleExactNotifications();
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }

  Future<List<int>> getPendingNotificationIds() async {
    if (!_ready) return [];
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final pending = await android?.pendingNotificationRequests() ?? [];
    return pending.map((r) => r.id).toList();
  }

  int notificationIdForTask(String taskId) {
    var hash = 0;
    for (var i = 0; i < taskId.length; i++) {
      hash = ((hash << 5) - hash) + taskId.codeUnitAt(i);
      hash = hash & 0x7fffffff;
    }
    return hash;
  }

  AndroidNotificationDetails get _androidDetails => AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        fullScreenIntent: true,
        playSound: true,
        enableVibration: true,
        ticker: 'Task reminder',
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            actionComplete,
            'Complete',
            showsUserInterface: false,
          ),
          const AndroidNotificationAction(
            actionSnooze,
            'Snooze',
            showsUserInterface: false,
          ),
          const AndroidNotificationAction(
            actionSkip,
            'Skip',
            showsUserInterface: false,
          ),
        ],
      );

  DateTime _applyQuietHours(DateTime when, AppSettings settings) {
    return ReminderPolicy.applyQuietHours(
      when,
      enabled: settings.quietHoursEnabled,
      startMinute: settings.quietStartMinute,
      endMinute: settings.quietEndMinute,
    );
  }

  Future<void> scheduleTaskReminder(Task task, {AppSettings? settings}) async {
    if (!_ready) return;
    if (!task.isActive) return;
    if (task.status == TaskStatus.missed) return;
    if (settings != null && !settings.notificationsEnabled) return;
    if (settings != null &&
        task.isRecurring &&
        !settings.recurringNotificationsEnabled) {
      return;
    }

    try {
      final enabled = await areNotificationsEnabled();
      if (!enabled) return;

      // Snoozed tasks should fire at the snooze target time, not at
      // (scheduledAt - original reminder offset), which can be in the past.
      var when = task.status == TaskStatus.snoozed
          ? task.scheduledAt
          : task.reminderAt;
      if (settings != null) {
        when = _applyQuietHours(when, settings);
      }
      if (!when.isAfter(DateTime.now())) return;

      await _refreshExactAllowed();
      final scheduled = tz.TZDateTime.from(when, tz.local);
      await _plugin.zonedSchedule(
        notificationIdForTask(task.id),
        task.title,
        task.description.isEmpty ? 'Task reminder' : task.description,
        scheduled,
        NotificationDetails(android: _androidDetails),
        androidScheduleMode: _scheduleMode,
        payload: task.id,
      );
    } catch (e) {
      await WarningService.instance.logError(
        'Notification',
        'Failed to schedule reminder for task ${task.id}',
        e,
      );
    }
  }

  Future<void> cancelTaskReminder(String taskId) async {
    if (!_ready) return;
    await _plugin.cancel(notificationIdForTask(taskId));
    await _plugin.cancel(notificationIdForTask('missed-$taskId'));
  }

  Future<void> rescheduleAll(List<Task> tasks, AppSettings settings) async {
    if (!_ready) return;
    await cancelAll();
    if (!settings.notificationsEnabled) return;
    await Future.wait(
      tasks.map((task) => scheduleTaskReminder(task, settings: settings)),
    );
  }

  Future<void> showMissedTaskNotification(Task task) async {
    if (!_ready) return;
    try {
      if (!await areNotificationsEnabled()) return;
      await _plugin.show(
        notificationIdForTask('missed-${task.id}'),
        'Missed task: ${task.title}',
        'This task passed its scheduled time without being completed.',
        NotificationDetails(android: _androidDetails),
        payload: task.id,
      );
    } catch (e) {
      await WarningService.instance.logError(
        'Notification',
        'Failed to show missed task notification',
        e,
      );
    }
  }

  Future<void> scheduleTestNotification({int seconds = 10}) async {
    if (!_ready) return;
    await _plugin.cancel(999001);
    await _refreshExactAllowed();
    final when = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    await _plugin.zonedSchedule(
      999001,
      'Test reminder',
      'Lock-screen notification test.',
      when,
      NotificationDetails(android: _androidDetails),
      androidScheduleMode: _scheduleMode,
    );
  }
}
