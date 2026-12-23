import 'package:flutter/material.dart';
import 'package:personal_todo/core/bs_date.dart';
import 'package:personal_todo/data/backup_service.dart';
import 'package:personal_todo/data/data_repository.dart';
import 'package:personal_todo/data/settings_repository.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/category.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/features/archive/archive_page.dart';
import 'package:personal_todo/features/history/history_page.dart';
import 'package:personal_todo/features/tags/tag_manager_page.dart';
import 'package:personal_todo/features/warnings/warnings_page.dart';
import 'package:personal_todo/services/notification_service.dart';
import 'package:personal_todo/services/warning_service.dart';
import 'package:uuid/uuid.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settingsRepo,
    required this.notifications,
    required this.backup,
    required this.tasks,
    required this.categories,
    required this.settings,
    required this.onSettingsChanged,
    this.onDataChanged,
  });

  final SettingsRepository settingsRepo;
  final NotificationService notifications;
  final BackupService backup;
  final TaskRepository tasks;
  final CategoryRepository categories;
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final VoidCallback? onDataChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static final List<IconData> _categoryIcons = [
    Icons.category,
    Icons.work,
    Icons.person,
    Icons.home,
    Icons.school,
    Icons.favorite,
    Icons.shopping_cart,
    Icons.fitness_center,
    Icons.lightbulb,
    Icons.event,
    Icons.attach_money,
    Icons.flight,
    Icons.restaurant,
    Icons.medical_services,
    Icons.code,
    Icons.menu_book,
  ];

  static const List<int> _accentColors = [
    0xFF00D4AA,
    0xFF6C63FF,
    0xFFFF6B6B,
    0xFF4ECDC4,
    0xFFFFE66D,
    0xFFA8E6CF,
    0xFFFF8A65,
    0xFF7986CB,
  ];

  static const List<int> _categoryColors = [
    0xFF1F6F5F,
    0xFF3F51B5,
    0xFFE53935,
    0xFFFB8C00,
    0xFF8E24AA,
    0xFF00897B,
    0xFF5D4037,
    0xFF546E7A,
  ];

  late AppSettings _settings;
  List<Category> _categories = [];
  int _warningCount = 0;
  bool _notificationPermission = false;
  bool _exactAlarmAllowed = false;
  bool _loadingStatus = true;

  final _data = DataRepository();

  @override
  void initState() {
    super.initState();
    _settings = widget.settings;
    _loadCategories();
    _loadStatus();
  }

  Future<void> _loadCategories() async {
    final cats = await widget.categories.getAll();
    if (mounted) setState(() => _categories = cats);
  }

  Future<void> _loadStatus() async {
    final count = await WarningService.instance.getWarningCount();
    final permission = await widget.notifications.areNotificationsEnabled();
    final exact = await widget.notifications.canScheduleExactNotifications();
    if (!mounted) return;
    setState(() {
      _warningCount = count;
      _notificationPermission = permission;
      _exactAlarmAllowed = exact;
      _loadingStatus = false;
    });
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      _settings = widget.settings;
    }
  }

  Future<void> _save(AppSettings next) async {
    final previous = _settings;
    final notificationSettingsChanged =
        next.notificationsEnabled != previous.notificationsEnabled ||
            next.missedNotificationsEnabled !=
                previous.missedNotificationsEnabled ||
            next.recurringNotificationsEnabled !=
                previous.recurringNotificationsEnabled ||
            next.quietHoursEnabled != previous.quietHoursEnabled ||
            next.quietStartMinute != previous.quietStartMinute ||
            next.quietEndMinute != previous.quietEndMinute ||
            next.snoozeMinutes.join(',') != previous.snoozeMinutes.join(',');

    if (mounted) setState(() => _settings = next);
    await widget.settingsRepo.save(next);

    if (notificationSettingsChanged) {
      final pending = await widget.tasks.getPendingReminders();
      await widget.notifications.rescheduleAll(pending, next);
    }
    widget.onSettingsChanged(next);
  }

  Future<void> _reloadSettings({bool notifyData = false}) async {
    final latest = await widget.settingsRepo.load();
    if (mounted) setState(() => _settings = latest);
    await _loadCategories();
    widget.onSettingsChanged(latest);
    if (notifyData) widget.onDataChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mode = _settings.dateDisplay;
    final nepali = _settings.language == AppLanguage.nepali;

    return Scaffold(
      appBar: AppBar(
        title: Text(nepali ? 'सेटिङ' : 'Settings'),
        actions: [
          IconButton(
            tooltip: 'Refresh status',
            onPressed: _loadStatus,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _section(context, 'General'),
          ListTile(
            leading: const Icon(Icons.language),
            title: const Text('Language'),
            subtitle: Text(_settings.language.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<AppLanguage>(
                title: 'Language',
                values: AppLanguage.values,
                labelOf: (e) => e.label,
                current: _settings.language,
              );
              if (value != null) {
                await _save(_settings.copyWith(language: value));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: const Text('Date display'),
            subtitle: Text(mode.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<DateDisplayMode>(
                title: 'Date display',
                values: DateDisplayMode.values,
                labelOf: (e) => e.label,
                current: _settings.dateDisplay,
              );
              if (value != null) {
                await _save(_settings.copyWith(dateDisplay: value));
              }
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.schedule),
            title: const Text('24-hour clock'),
            value: _settings.use24HourClock,
            onChanged: (v) => _save(_settings.copyWith(use24HourClock: v)),
          ),
          ListTile(
            leading: const Icon(Icons.view_week_outlined),
            title: const Text('Week starts on'),
            subtitle: Text(_weekdayLabel(_settings.weekStartDay, nepali)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final choice = await showDialog<int>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: const Text('Week starts on'),
                  children: [
                    for (var day = 1; day <= 7; day++)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, day),
                        child: Row(
                          children: [
                            if (_settings.weekStartDay == day)
                              const Icon(Icons.check, size: 18),
                            if (_settings.weekStartDay == day)
                              const SizedBox(width: 8),
                            Text(_weekdayLabel(day, nepali)),
                          ],
                        ),
                      ),
                  ],
                ),
              );
              if (choice != null) {
                await _save(_settings.copyWith(weekStartDay: choice));
              }
            },
          ),
          const Divider(),
          _section(context, 'Appearance'),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('Theme'),
            subtitle: Text(_settings.theme.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<ThemePreference>(
                title: 'Theme',
                values: ThemePreference.values,
                labelOf: (e) => e.label,
                current: _settings.theme,
              );
              if (value != null) await _save(_settings.copyWith(theme: value));
            },
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Accent color'),
            subtitle: Text(_accentColorName(_settings.accentColor)),
            trailing: CircleAvatar(
              radius: 14,
              backgroundColor: Color(_settings.accentColor),
            ),
            onTap: () => _pickAccentColor(),
          ),
          ListTile(
            leading: const Icon(Icons.format_size),
            title: const Text('Font size'),
            subtitle: Text('${_settings.fontSize.toStringAsFixed(1)}x'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Slider(
              value: _settings.fontSize.clamp(0.8, 1.5),
              min: 0.8,
              max: 1.5,
              divisions: 7,
              label: '${_settings.fontSize.toStringAsFixed(1)}x',
              onChanged: (v) {
                setState(() => _settings = _settings.copyWith(fontSize: v));
              },
              onChangeEnd: (v) {
                _save(_settings.copyWith(fontSize: v));
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.density_medium_outlined),
            title: const Text('Layout density'),
            subtitle: Text(_settings.layoutDensity.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<LayoutDensity>(
                title: 'Layout density',
                values: LayoutDensity.values,
                labelOf: (e) => e.label,
                current: _settings.layoutDensity,
              );
              if (value != null) {
                await _save(_settings.copyWith(layoutDensity: value));
              }
            },
          ),
          const Divider(),
          _section(context, 'Task defaults'),
          ListTile(
            leading: const Icon(Icons.notifications_none),
            title: const Text('Default reminder'),
            subtitle: Text(_reminderLabel(_settings.defaultReminderMinutes)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickInt(
                title: 'Default reminder',
                options: const {
                  0: 'At task time',
                  5: '5 minutes before',
                  10: '10 minutes before',
                  15: '15 minutes before',
                  30: '30 minutes before',
                  60: '1 hour before',
                },
                current: _settings.defaultReminderMinutes,
              );
              if (value != null) {
                await _save(_settings.copyWith(defaultReminderMinutes: value));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Default priority'),
            subtitle: Text(_settings.defaultPriority.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<TaskPriority>(
                title: 'Default priority',
                values: TaskPriority.values,
                labelOf: (e) => e.label,
                current: _settings.defaultPriority,
              );
              if (value != null) {
                await _save(_settings.copyWith(defaultPriority: value));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.hourglass_bottom),
            title: const Text('Default duration'),
            subtitle: Text(
              _settings.defaultDurationMinutes == 0
                  ? 'No default'
                  : '${_settings.defaultDurationMinutes} minutes',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickInt(
                title: 'Default duration (minutes)',
                options: const {
                  0: 'No default',
                  15: '15 minutes',
                  30: '30 minutes',
                  45: '45 minutes',
                  60: '1 hour',
                  120: '2 hours',
                },
                current: _settings.defaultDurationMinutes,
              );
              if (value != null) {
                await _save(_settings.copyWith(defaultDurationMinutes: value));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.category_outlined),
            title: const Text('Default category'),
            subtitle: Text(_categoryName(_settings.defaultCategoryId)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _pickDefaultCategory(),
          ),
          ListTile(
            leading: const Icon(Icons.repeat),
            title: const Text('Default recurrence'),
            subtitle: Text(_settings.defaultRecurrenceType.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<RecurrenceType>(
                title: 'Default recurrence',
                values: RecurrenceType.values,
                labelOf: (e) => e.label,
                current: _settings.defaultRecurrenceType,
              );
              if (value != null) {
                await _save(_settings.copyWith(defaultRecurrenceType: value));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.auto_awesome_motion_outlined),
            title: const Text('Missed task policy'),
            subtitle: Text(_settings.missedPolicy.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<MissedTaskPolicy>(
                title: 'Missed task policy',
                values: MissedTaskPolicy.values,
                labelOf: (e) => e.label,
                current: _settings.missedPolicy,
              );
              if (value != null) {
                await _save(_settings.copyWith(missedPolicy: value));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.redo),
            title: const Text('Carry-forward policy'),
            subtitle: Text(_settings.carryForwardPolicy.label),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final value = await _pickEnum<CarryForwardPolicy>(
                title: 'Carry-forward policy',
                values: CarryForwardPolicy.values,
                labelOf: (e) => e.label,
                current: _settings.carryForwardPolicy,
              );
              if (value != null) {
                await _save(_settings.copyWith(carryForwardPolicy: value));
              }
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.local_fire_department_outlined),
            title: const Text('Show streaks'),
            value: _settings.streaksEnabled,
            onChanged: (v) => _save(_settings.copyWith(streaksEnabled: v)),
          ),
          const Divider(),
          _section(context, 'Notifications'),
          if (_loadingStatus)
            const LinearProgressIndicator()
          else ...[
            ListTile(
              leading: Icon(
                _notificationPermission
                    ? Icons.notifications_active
                    : Icons.notifications_off_outlined,
                color: _notificationPermission ? scheme.primary : scheme.error,
              ),
              title: const Text('Notification permission'),
              subtitle: Text(
                _notificationPermission
                    ? 'Allowed by system'
                    : 'Not allowed — reminders cannot be shown',
              ),
              trailing: TextButton(
                onPressed: () async {
                  await widget.notifications.requestPermission();
                  await _loadStatus();
                },
                child: Text(_notificationPermission ? 'Check' : 'Allow'),
              ),
            ),
            ListTile(
              leading: Icon(
                _exactAlarmAllowed ? Icons.alarm_on : Icons.alarm_off_outlined,
                color: _exactAlarmAllowed ? scheme.primary : scheme.error,
              ),
              title: const Text('Exact alarm permission'),
              subtitle: Text(
                _exactAlarmAllowed
                    ? 'Exact reminders available'
                    : 'Using inexact reminders — may be delayed',
              ),
              trailing: TextButton(
                onPressed: () async {
                  await widget.notifications.requestExactAlarmPermission();
                  await _loadStatus();
                },
                child: const Text('Allow'),
              ),
            ),
          ],
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Task notifications'),
            value: _settings.notificationsEnabled,
            onChanged: (v) =>
                _save(_settings.copyWith(notificationsEnabled: v)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.error_outline),
            title: const Text('Missed-task notifications'),
            value: _settings.missedNotificationsEnabled,
            onChanged: (v) =>
                _save(_settings.copyWith(missedNotificationsEnabled: v)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.repeat),
            title: const Text('Recurring-task notifications'),
            value: _settings.recurringNotificationsEnabled,
            onChanged: (v) =>
                _save(_settings.copyWith(recurringNotificationsEnabled: v)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.nightlight_outlined),
            title: const Text('Quiet hours'),
            subtitle: Text(
              '${_fmtMinute(_settings.quietStartMinute)} → '
              '${_fmtMinute(_settings.quietEndMinute)}',
            ),
            value: _settings.quietHoursEnabled,
            onChanged: (v) => _save(_settings.copyWith(quietHoursEnabled: v)),
          ),
          if (_settings.quietHoursEnabled) ...[
            ListTile(
              title: const Text('Quiet start'),
              subtitle: Text(_fmtMinute(_settings.quietStartMinute)),
              onTap: () async {
                final picked = await _pickTime(
                  _settings.quietStartMinute,
                  'Quiet start',
                );
                if (picked != null) {
                  await _save(_settings.copyWith(quietStartMinute: picked));
                }
              },
            ),
            ListTile(
              title: const Text('Quiet end'),
              subtitle: Text(_fmtMinute(_settings.quietEndMinute)),
              onTap: () async {
                final picked = await _pickTime(
                  _settings.quietEndMinute,
                  'Quiet end',
                );
                if (picked != null) {
                  await _save(_settings.copyWith(quietEndMinute: picked));
                }
              },
            ),
          ],
          ListTile(
            leading: const Icon(Icons.snooze),
            title: const Text('Snooze options'),
            subtitle: Text(_settings.snoozeMinutes.join(', ')),
            trailing: const Icon(Icons.chevron_right),
            onTap: _editSnoozeOptions,
          ),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Test notification (10s)'),
            subtitle: const Text('Lock the phone to verify lock-screen alerts'),
            onTap: () async {
              final granted = await widget.notifications.requestPermission();
              final exact =
                  await widget.notifications.canScheduleExactNotifications();
              await widget.notifications.scheduleTestNotification(seconds: 10);
              await _loadStatus();
              if (!context.mounted) return;
              final msg = !granted
                  ? 'Notification permission is not granted. Allow it to see reminders.'
                  : exact
                      ? 'Test scheduled in 10s. Lock your phone to verify.'
                      : 'Test scheduled in 10s (inexact alarm mode — may be delayed).';
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(msg)));
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Tip: On Android, allow exact alarms and disable battery '
              'optimization for Personal Todo so reminders arrive on time.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const Divider(),
          _section(context, 'Categories & tags'),
          ..._categories.map(
            (c) => ListTile(
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: Color(c.colorValue),
                child: Icon(
                  _categoryIcon(c.iconCodePoint),
                  color: Colors.white,
                  size: 18,
                ),
              ),
              title: Text(c.name),
              subtitle: _settings.defaultCategoryId == c.id
                  ? const Text('Default category')
                  : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Edit category',
                    icon: const Icon(Icons.edit, size: 20),
                    onPressed: () => _editCategory(c),
                  ),
                  IconButton(
                    tooltip: 'Delete category',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () => _deleteCategory(c),
                  ),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Add category'),
            onTap: () => _editCategory(null),
          ),
          ListTile(
            leading: const Icon(Icons.label_outline),
            title: const Text('Manage tags'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TagManagerPage(tags: TagRepository()),
                ),
              );
              widget.onDataChanged?.call();
            },
          ),
          const Divider(),
          _section(context, 'Data'),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Export backup (JSON)'),
            subtitle: Text(_backupStatusText(mode, nepali)),
            onTap: () => _exportBackup(json: true),
          ),
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('Export tasks (CSV)'),
            onTap: () => _exportBackup(json: false),
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Import backup'),
            onTap: _importBackup,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.backup_outlined),
            title: const Text('Backup reminder'),
            subtitle: Text(
              _settings.backupReminderEnabled
                  ? 'Remind when no backup was exported recently'
                  : 'Disabled',
            ),
            value: _settings.backupReminderEnabled,
            onChanged: (v) =>
                _save(_settings.copyWith(backupReminderEnabled: v)),
          ),
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: const Text('Archived tasks'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ArchivePage(
                    tasks: widget.tasks,
                    notifications: widget.notifications,
                    settings: _settings,
                    onChanged: () {
                      _reloadSettings(notifyData: true);
                    },
                  ),
                ),
              );
              if (mounted) await _reloadSettings(notifyData: false);
            },
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Task history'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => HistoryPage(
                  tasks: widget.tasks,
                  notifications: widget.notifications,
                  settings: _settings,
                  onChanged: widget.onDataChanged,
                ),
              ),
            ).then((_) => widget.onDataChanged?.call()),
          ),
          ListTile(
            leading: const Icon(Icons.warning_amber_outlined),
            title: const Text('View warnings'),
            subtitle: Text('$_warningCount warning(s) logged'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const WarningsPage()),
              );
              await _loadStatus();
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_forever, color: scheme.error),
            title: Text(
              'Delete all application data',
              style: TextStyle(color: scheme.error),
            ),
            onTap: _clearAllData,
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'Personal Todo · v2.0.0 · Offline first · BS calendar',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  IconData _categoryIcon(int codePoint) {
    for (final icon in _categoryIcons) {
      if (icon.codePoint == codePoint) return icon;
    }
    return Icons.category;
  }

  String _backupStatusText(DateDisplayMode mode, bool nepali) {
    final last = _settings.lastBackupTimestamp;
    if (last == null) return 'Never backed up';
    return 'Last backup: ${BsDateHelper.formatTaskDate(last, mode: mode, nepali: nepali)}';
  }

  String _reminderLabel(int minutes) {
    if (minutes == 0) return 'At task time';
    if (minutes >= 60) return '${minutes ~/ 60} hour(s) before';
    return '$minutes minutes before';
  }

  String _categoryName(String? id) {
    if (id == null) return 'None';
    for (final c in _categories) {
      if (c.id == id) return c.name;
    }
    return 'None';
  }

  String _weekdayLabel(int day, bool nepali) {
    final index = (day - 1) % 7;
    return nepali
        ? BsDateHelper.weekdayFullNepali[index]
        : BsDateHelper.weekdayShort[index];
  }

  String _fmtMinute(int minuteOfDay) {
    final h = minuteOfDay ~/ 60;
    final m = minuteOfDay % 60;
    if (_settings.use24HourClock) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }
    final suffix = h >= 12 ? 'PM' : 'AM';
    final hour12 = h % 12 == 0 ? 12 : h % 12;
    return '$hour12:${m.toString().padLeft(2, '0')} $suffix';
  }

  String _accentColorName(int color) {
    return switch (color) {
      0xFF00D4AA => 'Teal',
      0xFF6C63FF => 'Purple',
      0xFFFF6B6B => 'Red',
      0xFF4ECDC4 => 'Cyan',
      0xFFFFE66D => 'Yellow',
      0xFFA8E6CF => 'Mint',
      0xFFFF8A65 => 'Coral',
      0xFF7986CB => 'Indigo',
      _ => 'Custom',
    };
  }

  Future<T?> _pickEnum<T>({
    required String title,
    required List<T> values,
    required String Function(T) labelOf,
    required T current,
  }) {
    return showDialog<T>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: values
            .map(
              (v) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, v),
                child: Row(
                  children: [
                    if (v == current) const Icon(Icons.check, size: 18),
                    if (v == current) const SizedBox(width: 8),
                    Text(labelOf(v)),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Future<int?> _pickInt({
    required String title,
    required Map<int, String> options,
    required int current,
  }) {
    return showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: options.entries
            .map(
              (e) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, e.key),
                child: Row(
                  children: [
                    if (e.key == current) const Icon(Icons.check, size: 18),
                    if (e.key == current) const SizedBox(width: 8),
                    Text(e.value),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Future<int?> _pickTime(int minuteOfDay, String helpText) async {
    final picked = await showTimePicker(
      context: context,
      helpText: helpText,
      initialTime: TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(alwaysUse24HourFormat: _settings.use24HourClock),
        child: child!,
      ),
    );
    if (picked == null) return null;
    return picked.hour * 60 + picked.minute;
  }

  Future<void> _pickAccentColor() async {
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accent color'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: _accentColors
              .map(
                (c) => InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => Navigator.pop(context, c),
                  child: CircleAvatar(
                    radius: 24,
                    backgroundColor: Color(c),
                    child: _settings.accentColor == c
                        ? Icon(
                            Icons.check,
                            color: Color(c).computeLuminance() > 0.55
                                ? Colors.black
                                : Colors.white,
                          )
                        : null,
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
    if (value != null) {
      await _save(_settings.copyWith(accentColor: value));
    }
  }

  Future<void> _pickDefaultCategory() async {
    final value = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Default category'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('None'),
          ),
          ..._categories.map(
            (c) => SimpleDialogOption(
              onPressed: () => Navigator.pop(context, c.id),
              child: Text(c.name),
            ),
          ),
        ],
      ),
    );
    if (value == null) return;
    await _save(
      value.isEmpty
          ? _settings.copyWith(clearDefaultCategory: true)
          : _settings.copyWith(defaultCategoryId: value),
    );
  }

  Future<void> _editSnoozeOptions() async {
    final controller = TextEditingController(
      text: _settings.snoozeMinutes.join(','),
    );
    final result = await showDialog<List<int>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Snooze options (minutes)'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'e.g. 5,10,15,30,60',
            helperText: 'Comma-separated values from 1 to 1440',
          ),
          keyboardType: TextInputType.number,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final values = controller.text
                  .split(',')
                  .map((e) => int.tryParse(e.trim()) ?? 0)
                  .where((e) => e > 0 && e <= 1440)
                  .toSet()
                  .toList()
                ..sort();
              Navigator.pop(context, values);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && result.isNotEmpty) {
      await _save(_settings.copyWith(snoozeMinutes: result));
    }
  }

  Future<void> _editCategory(Category? existing) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    var colorValue = existing?.colorValue ?? _categoryColors.first;
    var iconCodePoint = existing?.iconCodePoint ?? Icons.category.codePoint;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add category' : 'Edit category'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  autofocus: existing == null,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 16),
                const Text('Color'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _categoryColors
                      .map(
                        (c) => InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => setDialogState(() => colorValue = c),
                          child: CircleAvatar(
                            radius: 18,
                            backgroundColor: Color(c),
                            child: colorValue == c
                                ? const Icon(
                                    Icons.check,
                                    color: Colors.white,
                                    size: 18,
                                  )
                                : null,
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
                const Text('Icon'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _categoryIcons
                      .map(
                        (icon) => ChoiceChip(
                          label: Icon(icon, size: 18),
                          selected: iconCodePoint == icon.codePoint,
                          onSelected: (_) => setDialogState(
                            () => iconCodePoint = icon.codePoint,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(existing == null ? 'Add' : 'Save'),
            ),
          ],
        ),
      ),
    );
    final name = nameController.text.trim();
    nameController.dispose();
    if (result != true || name.isEmpty) return;

    if (existing == null) {
      await widget.categories.create(
        Category(
          id: const Uuid().v4(),
          name: name,
          colorValue: colorValue,
          iconCodePoint: iconCodePoint,
        ),
      );
    } else {
      await widget.categories.update(
        existing.copyWith(
          name: name,
          colorValue: colorValue,
          iconCodePoint: iconCodePoint,
        ),
      );
    }
    await _loadCategories();
    widget.onDataChanged?.call();
  }

  Future<void> _deleteCategory(Category category) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text(
          'Delete "${category.name}"? Tasks in this category will become '
          'uncategorized.',
        ),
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
    if (result == true) {
      await widget.categories.delete(category.id);
      if (_settings.defaultCategoryId == category.id) {
        await widget.settingsRepo.save(
          _settings.copyWith(clearDefaultCategory: true),
        );
        _settings = _settings.copyWith(clearDefaultCategory: true);
        widget.onSettingsChanged(_settings);
      }
      await _loadCategories();
      widget.onDataChanged?.call();
    }
  }

  Future<void> _exportBackup({required bool json}) async {
    try {
      if (json) {
        await widget.backup.exportToFile();
      } else {
        await widget.backup.exportCsvToFile();
      }
      await _reloadSettings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(json ? 'Backup exported.' : 'CSV exported.')),
      );
    } catch (e) {
      await WarningService.instance.logError('Backup', 'Export failed', e);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _importBackup() async {
    try {
      final count = await widget.backup.importFromPicker();
      if (count == null || !mounted) return;
      final latest = await widget.settingsRepo.load();
      if (mounted) setState(() => _settings = latest);
      final pending = await widget.tasks.getPendingReminders();
      await widget.notifications.rescheduleAll(pending, latest);
      widget.onSettingsChanged(latest);
      widget.onDataChanged?.call();
      await _loadCategories();
      await _loadStatus();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Imported $count task(s).')));
    } catch (e) {
      await WarningService.instance.logError('Backup', 'Import failed', e);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Import failed: $e')));
    }
  }

  Future<void> _clearAllData() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all application data?'),
        content: const Text('This cannot be undone unless you have a backup.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.notifications.cancelAll();
      await _data.clearAllData();
      await _reloadSettings(notifyData: true);
      await _loadStatus();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All application data deleted.')),
      );
    } catch (e) {
      await WarningService.instance.logError('Data', 'Clear failed', e);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not clear data: $e')));
    }
  }
}
