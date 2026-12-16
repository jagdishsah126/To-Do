import 'package:flutter/material.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/recurrence.dart';
import 'package:personal_todo/features/common/bs_date_picker.dart';
import 'package:personal_todo/services/notification_service.dart';
import 'package:personal_todo/services/warning_service.dart';

/// Fast task creation dialog: only title, date and time are visible; optional
/// settings (category, priority, reminder) stay behind defaults.
Future<void> showQuickAddDialog({
  required BuildContext context,
  required TaskRepository tasks,
  required NotificationService notifications,
  required AppSettings settings,
  required VoidCallback onChanged,
}) async {
  final titleController = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final now = DateTime.now().add(const Duration(minutes: 2));
  DateTime selectedDate = DateTime(now.year, now.month, now.day);
  TimeOfDay selectedTime = TimeOfDay(hour: now.hour, minute: now.minute);
  var saving = false;

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Quick Add Task'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Task title',
                  hintText: 'What needs to be done?',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event),
                      title: const Text('Date'),
                      subtitle: Text(
                        BsDateHelper.formatTaskDate(
                          selectedDate,
                          mode: settings.dateDisplay,
                          withTime: false,
                          nepali: settings.language == AppLanguage.nepali,
                        ),
                      ),
                      onTap: () async {
                        final picked = await showBsDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                          title: 'Task date',
                          settings: settings,
                        );
                        if (picked != null) {
                          setState(() {
                            selectedDate = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                            );
                          });
                        }
                      },
                    ),
                  ),
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.access_time),
                      title: const Text('Time'),
                      subtitle: Text(
                        BsDateHelper.timeLabel(
                          DateTime(
                            2000,
                            1,
                            1,
                            selectedTime.hour,
                            selectedTime.minute,
                          ),
                          use24Hour: settings.use24HourClock,
                        ),
                      ),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: selectedTime,
                          builder: (context, child) => MediaQuery(
                            data: MediaQuery.of(context).copyWith(
                              alwaysUse24HourFormat: settings.use24HourClock,
                            ),
                            child: child!,
                          ),
                        );
                        if (picked != null) {
                          setState(() => selectedTime = picked);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    final scheduledAt = DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day,
                      selectedTime.hour,
                      selectedTime.minute,
                    );
                    if (scheduledAt.isBefore(DateTime.now())) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Cannot schedule in the past'),
                        ),
                      );
                      return;
                    }
                    setState(() => saving = true);
                    try {
                      final task = await tasks.createTask(
                        title: titleController.text,
                        scheduledAt: scheduledAt,
                        priority: settings.defaultPriority,
                        categoryId: settings.defaultCategoryId,
                        reminderMinutesBefore:
                            settings.defaultReminderMinutes,
                        durationMinutes: settings.defaultDurationMinutes,
                        recurrence: _defaultRule(
                          settings.defaultRecurrenceType,
                          scheduledAt.weekday,
                        ),
                      );
                      await notifications.scheduleTaskReminder(
                        task,
                        settings: settings,
                      );
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                      onChanged();
                    } catch (e) {
                      await WarningService.instance.logError(
                        'QuickAdd',
                        'Failed to quick add task',
                        e,
                      );
                      if (dialogContext.mounted) {
                        setState(() => saving = false);
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(content: Text('Could not add task: $e')),
                        );
                      }
                    }
                  },
            child: Text(saving ? 'Adding...' : 'Add'),
          ),
        ],
      ),
    ),
  );
  titleController.dispose();
}

RecurrenceRule _defaultRule(RecurrenceType type, int weekday) {
  if (type == RecurrenceType.none) return const RecurrenceRule();
  return RecurrenceRule(
    type: type,
    weekdays: (type == RecurrenceType.selectedWeekdays ||
            type == RecurrenceType.monthlyWeekday)
        ? [weekday]
        : const [],
    weekOrdinal: type == RecurrenceType.monthlyWeekday ? 1 : null,
  );
}
