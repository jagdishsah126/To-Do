import 'package:flutter/material.dart';
import 'package:personal_todo/data/backup_service.dart';
import 'package:personal_todo/data/settings_repository.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/features/calendar/calendar_page.dart';
import 'package:personal_todo/features/search/search_page.dart';
import 'package:personal_todo/features/settings/settings_page.dart';
import 'package:personal_todo/features/statistics/statistics_page.dart';
import 'package:personal_todo/features/today/today_page.dart';
import 'package:personal_todo/features/upcoming/upcoming_page.dart';
import 'package:personal_todo/services/notification_service.dart';
import 'package:personal_todo/theme/app_theme.dart';

class TodoApp extends StatefulWidget {
  const TodoApp({
    super.key,
    required this.tasks,
    required this.categories,
    required this.settingsRepo,
    required this.notifications,
    required this.backup,
    required this.initialSettings,
  });

  final TaskRepository tasks;
  final CategoryRepository categories;
  final SettingsRepository settingsRepo;
  final NotificationService notifications;
  final BackupService backup;
  final AppSettings initialSettings;

  @override
  State<TodoApp> createState() => _TodoAppState();
}

class _TodoAppState extends State<TodoApp> {
  late AppSettings _settings = widget.initialSettings;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  int _index = 0;
  int _token = 0;

  void _refresh() => setState(() => _token++);

  ThemeMode get _themeMode => switch (_settings.theme) {
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
        ThemePreference.system => ThemeMode.system,
      };

  Future<void> _openSearch() async {
    // The State's own context sits above MaterialApp, so it has no Navigator.
    // Push through the app's navigator key instead.
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => SearchPage(
          tasks: widget.tasks,
          categories: widget.categories,
          notifications: widget.notifications,
          settings: _settings,
          onChanged: _refresh,
        ),
      ),
    );
    _refresh();
  }

  /// Pages are rebuilt with the current settings so appearance and behavior
  /// changes apply immediately on every tab.
  List<Widget> _buildPages() => [
        TodayPage(
          key: ValueKey('today-$_token'),
          tasks: widget.tasks,
          categories: widget.categories,
          notifications: widget.notifications,
          settings: _settings,
          onChanged: _refresh,
          onOpenSearch: _openSearch,
        ),
        UpcomingPage(
          key: ValueKey('upcoming-$_token'),
          tasks: widget.tasks,
          categories: widget.categories,
          notifications: widget.notifications,
          settings: _settings,
          onChanged: _refresh,
        ),
        CalendarPage(
          key: ValueKey('calendar-$_token'),
          tasks: widget.tasks,
          categories: widget.categories,
          notifications: widget.notifications,
          settings: _settings,
          onChanged: _refresh,
        ),
        StatisticsPage(
          key: ValueKey('stats-$_token'),
          tasks: widget.tasks,
          settings: _settings,
        ),
        SettingsPage(
          key: const ValueKey('settings-page'),
          settingsRepo: widget.settingsRepo,
          notifications: widget.notifications,
          backup: widget.backup,
          tasks: widget.tasks,
          categories: widget.categories,
          settings: _settings,
          onSettingsChanged: (value) {
            setState(() {
              _settings = value;
              _token++;
            });
          },
          onDataChanged: _refresh,
        ),
      ];

  String _label(String english, String nepali) =>
      _settings.language == AppLanguage.nepali ? nepali : english;

  @override
  Widget build(BuildContext context) {
    final pages = _buildPages();
    final accent = Color(_settings.accentColor);

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Personal Todo',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: buildAppTheme(
        settings: _settings,
        brightness: Brightness.light,
      ),
      darkTheme: buildAppTheme(
        settings: _settings,
        brightness: Brightness.dark,
      ),
      home: Builder(
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          final dark = Theme.of(context).brightness == Brightness.dark;
          return Scaffold(
            body: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(_index),
                child: pages[_index],
              ),
            ),
            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF0F1420) : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
              ),
              child: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (i) => setState(() => _index = i),
                backgroundColor: Colors.transparent,
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.today_outlined),
                    selectedIcon: Icon(Icons.today, color: accent),
                    label: _label('Today', 'आज'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.upcoming_outlined),
                    selectedIcon: Icon(Icons.upcoming, color: accent),
                    label: _label('Upcoming', 'आगामी'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.calendar_month_outlined),
                    selectedIcon: Icon(Icons.calendar_month, color: accent),
                    label: _label('Calendar', 'पात्रो'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.bar_chart_outlined),
                    selectedIcon: Icon(Icons.bar_chart, color: accent),
                    label: _label('Stats', 'तथ्याङ्क'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings, color: accent),
                    label: _label('Settings', 'सेटिङ'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
