/// Pure reminder scheduling policies shared by the notification service and
/// unit tests.
class ReminderPolicy {
  const ReminderPolicy._();

  static bool isInQuietHours(
    DateTime when, {
    required bool enabled,
    required int startMinute,
    required int endMinute,
  }) {
    if (!enabled || startMinute == endMinute) return false;
    final minutes = when.hour * 60 + when.minute;
    if (startMinute < endMinute) {
      return minutes >= startMinute && minutes < endMinute;
    }
    return minutes >= startMinute || minutes < endMinute;
  }

  /// Moves a notification time out of quiet hours to the first allowed moment.
  static DateTime applyQuietHours(
    DateTime when, {
    required bool enabled,
    required int startMinute,
    required int endMinute,
  }) {
    if (!enabled || startMinute == endMinute) return when;
    if (!isInQuietHours(
      when,
      enabled: enabled,
      startMinute: startMinute,
      endMinute: endMinute,
    )) {
      return when;
    }

    final endHour = endMinute ~/ 60;
    final endMin = endMinute % 60;
    var adjusted = DateTime(when.year, when.month, when.day, endHour, endMin);
    if (!adjusted.isAfter(when)) {
      adjusted = DateTime(
        when.year,
        when.month,
        when.day + 1,
        endHour,
        endMin,
      );
    }
    return adjusted;
  }

  static DateTime snoozeUntil(DateTime now, Duration by) => now.add(by);
}
