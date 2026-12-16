enum TaskStatus {
  upcoming,
  due,
  inProgress,
  completed,
  skipped,
  snoozed,
  missed,
  cancelled,
  archived;

  static TaskStatus fromStorage(String value) => TaskStatus.values.firstWhere(
        (e) => e.name == value,
        orElse: () => TaskStatus.upcoming,
      );
}

enum TaskPriority {
  low,
  normal,
  high,
  urgent;

  static TaskPriority fromStorage(String value) =>
      TaskPriority.values.firstWhere(
        (e) => e.name == value,
        orElse: () => TaskPriority.normal,
      );

  String get label => switch (this) {
        TaskPriority.low => 'Low',
        TaskPriority.normal => 'Normal',
        TaskPriority.high => 'High',
        TaskPriority.urgent => 'Urgent',
      };
}

enum RecurrenceType {
  none,
  daily,
  weekdays,
  weekly,
  selectedWeekdays,
  monthly,
  monthlyWeekday,
  yearly;

  static RecurrenceType fromStorage(String value) =>
      RecurrenceType.values.firstWhere(
        (e) => e.name == value,
        orElse: () => RecurrenceType.none,
      );

  String get label => switch (this) {
        RecurrenceType.none => 'None',
        RecurrenceType.daily => 'Daily',
        RecurrenceType.weekdays => 'Weekdays',
        RecurrenceType.weekly => 'Weekly',
        RecurrenceType.selectedWeekdays => 'Selected weekdays',
        RecurrenceType.monthly => 'Monthly',
        RecurrenceType.monthlyWeekday => 'Monthly (weekday)',
        RecurrenceType.yearly => 'Yearly',
      };
}

enum DateDisplayMode {
  bsOnly,
  adOnly,
  bsAndAd;

  static DateDisplayMode fromStorage(String value) =>
      DateDisplayMode.values.firstWhere(
        (e) => e.name == value,
        orElse: () => DateDisplayMode.bsOnly,
      );

  String get label => switch (this) {
        DateDisplayMode.bsOnly => 'BS only',
        DateDisplayMode.adOnly => 'AD only',
        DateDisplayMode.bsAndAd => 'BS + AD',
      };
}

enum ThemePreference {
  system,
  light,
  dark;

  static ThemePreference fromStorage(String value) =>
      ThemePreference.values.firstWhere(
        (e) => e.name == value,
        orElse: () => ThemePreference.system,
      );

  String get label => switch (this) {
        ThemePreference.system => 'System',
        ThemePreference.light => 'Light',
        ThemePreference.dark => 'Dark',
      };
}

enum MissedTaskPolicy {
  markMissed,
  keepOverdue,
  moveTomorrow,
  askUser;

  static MissedTaskPolicy fromStorage(String value) =>
      MissedTaskPolicy.values.firstWhere(
        (e) => e.name == value,
        orElse: () => MissedTaskPolicy.keepOverdue,
      );

  String get label => switch (this) {
        MissedTaskPolicy.markMissed => 'Mark as missed',
        MissedTaskPolicy.keepOverdue => 'Keep overdue',
        MissedTaskPolicy.moveTomorrow => 'Move to tomorrow',
        MissedTaskPolicy.askUser => 'Ask me',
      };
}

enum CarryForwardPolicy {
  keepOverdue,
  moveTomorrow,
  markMissed,
  askUser;

  static CarryForwardPolicy fromStorage(String value) =>
      CarryForwardPolicy.values.firstWhere(
        (e) => e.name == value,
        orElse: () => CarryForwardPolicy.keepOverdue,
      );

  String get label => switch (this) {
        CarryForwardPolicy.keepOverdue => 'Keep overdue',
        CarryForwardPolicy.moveTomorrow => 'Move to tomorrow',
        CarryForwardPolicy.markMissed => 'Mark as missed',
        CarryForwardPolicy.askUser => 'Ask me',
      };
}

enum AppLanguage {
  english,
  nepali;

  static AppLanguage fromStorage(String value) =>
      AppLanguage.values.firstWhere(
        (e) => e.name == value,
        orElse: () => AppLanguage.english,
      );

  String get label => switch (this) {
        AppLanguage.english => 'English',
        AppLanguage.nepali => 'नेपाली',
      };
}

enum LayoutDensity {
  comfortable,
  compact;

  static LayoutDensity fromStorage(String value) =>
      LayoutDensity.values.firstWhere(
        (e) => e.name == value,
        orElse: () => LayoutDensity.comfortable,
      );

  String get label => switch (this) {
        LayoutDensity.comfortable => 'Comfortable',
        LayoutDensity.compact => 'Compact',
      };
}

enum RecurrenceEditScope {
  thisOccurrence,
  thisAndFuture,
  entireSeries;

  String get label => switch (this) {
        RecurrenceEditScope.thisOccurrence => 'This occurrence',
        RecurrenceEditScope.thisAndFuture => 'This and future occurrences',
        RecurrenceEditScope.entireSeries => 'Entire series',
      };
}
