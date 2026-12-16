import 'package:personal_todo/domain/enums.dart';

class AppSettings {
  const AppSettings({
    this.theme = ThemePreference.system,
    this.dateDisplay = DateDisplayMode.bsOnly,
    this.defaultReminderMinutes = 0,
    this.notificationsEnabled = true,
    this.missedNotificationsEnabled = true,
    this.recurringNotificationsEnabled = true,
    this.snoozeMinutes = const [5, 10, 15, 30, 60],
    this.quietHoursEnabled = false,
    this.quietStartMinute = 22 * 60 + 30,
    this.quietEndMinute = 7 * 60,
    this.missedPolicy = MissedTaskPolicy.keepOverdue,
    this.use24HourClock = false,
    this.accentColor = 0xFF00D4AA,
    this.fontSize = 1.0,
    this.streaksEnabled = true,
    this.backupReminderEnabled = true,
    this.lastBackupTimestamp,
    this.carryForwardPolicy = CarryForwardPolicy.keepOverdue,
    this.language = AppLanguage.english,
    this.weekStartDay = 1,
    this.defaultDurationMinutes = 0,
    this.defaultPriority = TaskPriority.normal,
    this.defaultCategoryId,
    this.defaultRecurrenceType = RecurrenceType.none,
    this.layoutDensity = LayoutDensity.comfortable,
  });

  final ThemePreference theme;
  final DateDisplayMode dateDisplay;
  final int defaultReminderMinutes;
  final bool notificationsEnabled;
  final bool missedNotificationsEnabled;
  final bool recurringNotificationsEnabled;
  final List<int> snoozeMinutes;
  final bool quietHoursEnabled;
  final int quietStartMinute;
  final int quietEndMinute;
  final MissedTaskPolicy missedPolicy;
  final bool use24HourClock;
  final int accentColor;
  final double fontSize;
  final bool streaksEnabled;
  final bool backupReminderEnabled;
  final DateTime? lastBackupTimestamp;
  final CarryForwardPolicy carryForwardPolicy;
  final AppLanguage language;
  final int weekStartDay;
  final int defaultDurationMinutes;
  final TaskPriority defaultPriority;
  final String? defaultCategoryId;
  final RecurrenceType defaultRecurrenceType;
  final LayoutDensity layoutDensity;

  bool get isCompact => layoutDensity == LayoutDensity.compact;

  AppSettings copyWith({
    ThemePreference? theme,
    DateDisplayMode? dateDisplay,
    int? defaultReminderMinutes,
    bool? notificationsEnabled,
    bool? missedNotificationsEnabled,
    bool? recurringNotificationsEnabled,
    List<int>? snoozeMinutes,
    bool? quietHoursEnabled,
    int? quietStartMinute,
    int? quietEndMinute,
    MissedTaskPolicy? missedPolicy,
    bool? use24HourClock,
    int? accentColor,
    double? fontSize,
    bool? streaksEnabled,
    bool? backupReminderEnabled,
    DateTime? lastBackupTimestamp,
    bool clearLastBackupTimestamp = false,
    CarryForwardPolicy? carryForwardPolicy,
    AppLanguage? language,
    int? weekStartDay,
    int? defaultDurationMinutes,
    TaskPriority? defaultPriority,
    String? defaultCategoryId,
    bool clearDefaultCategory = false,
    RecurrenceType? defaultRecurrenceType,
    LayoutDensity? layoutDensity,
  }) {
    return AppSettings(
      theme: theme ?? this.theme,
      dateDisplay: dateDisplay ?? this.dateDisplay,
      defaultReminderMinutes:
          defaultReminderMinutes ?? this.defaultReminderMinutes,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      missedNotificationsEnabled:
          missedNotificationsEnabled ?? this.missedNotificationsEnabled,
      recurringNotificationsEnabled: recurringNotificationsEnabled ??
          this.recurringNotificationsEnabled,
      snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStartMinute: quietStartMinute ?? this.quietStartMinute,
      quietEndMinute: quietEndMinute ?? this.quietEndMinute,
      missedPolicy: missedPolicy ?? this.missedPolicy,
      use24HourClock: use24HourClock ?? this.use24HourClock,
      accentColor: accentColor ?? this.accentColor,
      fontSize: fontSize ?? this.fontSize,
      streaksEnabled: streaksEnabled ?? this.streaksEnabled,
      backupReminderEnabled: backupReminderEnabled ?? this.backupReminderEnabled,
      lastBackupTimestamp: clearLastBackupTimestamp
          ? null
          : (lastBackupTimestamp ?? this.lastBackupTimestamp),
      carryForwardPolicy: carryForwardPolicy ?? this.carryForwardPolicy,
      language: language ?? this.language,
      weekStartDay: weekStartDay ?? this.weekStartDay,
      defaultDurationMinutes:
          defaultDurationMinutes ?? this.defaultDurationMinutes,
      defaultPriority: defaultPriority ?? this.defaultPriority,
      defaultCategoryId:
          clearDefaultCategory ? null : (defaultCategoryId ?? this.defaultCategoryId),
      defaultRecurrenceType:
          defaultRecurrenceType ?? this.defaultRecurrenceType,
      layoutDensity: layoutDensity ?? this.layoutDensity,
    );
  }

  Map<String, String> toStorageMap() => {
        'theme': theme.name,
        'dateDisplay': dateDisplay.name,
        'defaultReminderMinutes': '$defaultReminderMinutes',
        'notificationsEnabled': '$notificationsEnabled',
        'missedNotificationsEnabled': '$missedNotificationsEnabled',
        'recurringNotificationsEnabled': '$recurringNotificationsEnabled',
        'snoozeMinutes': snoozeMinutes.join(','),
        'quietHoursEnabled': '$quietHoursEnabled',
        'quietStartMinute': '$quietStartMinute',
        'quietEndMinute': '$quietEndMinute',
        'missedPolicy': missedPolicy.name,
        'use24HourClock': '$use24HourClock',
        'accentColor': '$accentColor',
        'fontSize': '$fontSize',
        'streaksEnabled': '$streaksEnabled',
        'backupReminderEnabled': '$backupReminderEnabled',
        'lastBackupTimestamp': lastBackupTimestamp?.toIso8601String() ?? '',
        'carryForwardPolicy': carryForwardPolicy.name,
        'language': language.name,
        'weekStartDay': '$weekStartDay',
        'defaultDurationMinutes': '$defaultDurationMinutes',
        'defaultPriority': defaultPriority.name,
        'defaultCategoryId': defaultCategoryId ?? '',
        'defaultRecurrenceType': defaultRecurrenceType.name,
        'layoutDensity': layoutDensity.name,
      };

  factory AppSettings.fromStorageMap(Map<String, String> map) {
    final snooze = (map['snoozeMinutes'] ?? '5,10,15,30,60')
        .split(',')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .where((e) => e > 0 && e <= 1440)
        .toSet()
        .toList()
      ..sort();
    final weekStart = int.tryParse(map['weekStartDay'] ?? '1') ?? 1;
    final fontSize = double.tryParse(map['fontSize'] ?? '1.0') ?? 1.0;
    final duration = int.tryParse(map['defaultDurationMinutes'] ?? '0') ?? 0;

    return AppSettings(
      theme: ThemePreference.fromStorage(map['theme'] ?? 'system'),
      dateDisplay: DateDisplayMode.fromStorage(map['dateDisplay'] ?? 'bsOnly'),
      defaultReminderMinutes:
          (int.tryParse(map['defaultReminderMinutes'] ?? '0') ?? 0).clamp(0, 10080),
      notificationsEnabled: (map['notificationsEnabled'] ?? 'true') == 'true',
      missedNotificationsEnabled:
          (map['missedNotificationsEnabled'] ?? 'true') == 'true',
      recurringNotificationsEnabled:
          (map['recurringNotificationsEnabled'] ?? 'true') == 'true',
      snoozeMinutes: snooze.isEmpty ? const [5, 10, 15, 30, 60] : snooze,
      quietHoursEnabled: (map['quietHoursEnabled'] ?? 'false') == 'true',
      quietStartMinute:
          (int.tryParse(map['quietStartMinute'] ?? '1350') ?? 1350).clamp(0, 1439),
      quietEndMinute:
          (int.tryParse(map['quietEndMinute'] ?? '420') ?? 420).clamp(0, 1439),
      missedPolicy:
          MissedTaskPolicy.fromStorage(map['missedPolicy'] ?? 'keepOverdue'),
      use24HourClock: (map['use24HourClock'] ?? 'false') == 'true',
      accentColor: int.tryParse(map['accentColor'] ?? '0xFF00D4AA') ?? 0xFF00D4AA,
      fontSize: fontSize.clamp(0.8, 1.5),
      streaksEnabled: (map['streaksEnabled'] ?? 'true') == 'true',
      backupReminderEnabled: (map['backupReminderEnabled'] ?? 'true') == 'true',
      lastBackupTimestamp:
          map['lastBackupTimestamp'] != null && (map['lastBackupTimestamp'] ?? '').isNotEmpty
              ? DateTime.tryParse(map['lastBackupTimestamp']!)
              : null,
      carryForwardPolicy: CarryForwardPolicy.fromStorage(
        map['carryForwardPolicy'] ?? 'keepOverdue',
      ),
      language: AppLanguage.fromStorage(map['language'] ?? 'english'),
      weekStartDay: weekStart >= 1 && weekStart <= 7 ? weekStart : 1,
      defaultDurationMinutes: duration < 0 ? 0 : duration,
      defaultPriority:
          TaskPriority.fromStorage(map['defaultPriority'] ?? 'normal'),
      defaultCategoryId: (map['defaultCategoryId'] ?? '').isEmpty
          ? null
          : map['defaultCategoryId'],
      defaultRecurrenceType: RecurrenceType.fromStorage(
        map['defaultRecurrenceType'] ?? 'none',
      ),
      layoutDensity:
          LayoutDensity.fromStorage(map['layoutDensity'] ?? 'comfortable'),
    );
  }
}
