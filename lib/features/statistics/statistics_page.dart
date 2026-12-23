import 'package:flutter/material.dart';
import 'package:personal_todo/data/task_repository.dart';
import 'package:personal_todo/domain/app_settings.dart';
import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/task.dart';

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({
    super.key,
    required this.tasks,
    required this.settings,
  });

  final TaskRepository tasks;
  final AppSettings settings;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  late Future<List<Task>> _future;
  late Future<CompletionStreaks> _streakFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.tasks.getAll();
    _streakFuture = widget.tasks.getDurationStreakCount();
  }

  Future<void> _reload() async {
    setState(_load);
    try {
      await Future.wait<Object>([_future, _streakFuture]);
    } catch (_) {
      // Errors are surfaced by the FutureBuilders.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistics'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<Task>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load statistics.'),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _reload, child: const Text('Retry')),
                ],
              ),
            );
          }
          return _buildStats(context, snapshot.data ?? []);
        },
      ),
    );
  }

  Widget _buildStats(BuildContext context, List<Task> tasks) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day + 1);

    List<Task> between(DateTime start, DateTime end) => tasks
        .where(
          (t) => !t.scheduledAt.isBefore(start) && t.scheduledAt.isBefore(end),
        )
        .toList();

    final todayTasks = between(todayStart, todayEnd);
    final weekStart = todayStart.subtract(const Duration(days: 6));
    final weekTasks = between(weekStart, todayEnd);
    final monthStart = DateTime(now.year, now.month, 1);
    final monthTasks = between(monthStart, todayEnd);

    int countStatus(List<Task> list, TaskStatus status) =>
        list.where((t) => t.status == status).length;

    int percent(int done, int total) =>
        total == 0 ? 0 : (done * 100 / total).round();

    final totalCompleted = tasks.where((t) => t.isCompleted).length;
    final totalPending =
        tasks.where((t) => t.isActive && t.status != TaskStatus.missed).length;
    final totalSkipped =
        tasks.where((t) => t.status == TaskStatus.skipped).length;
    final totalArchived = tasks.where((t) => t.isArchived).length;
    final totalMissed =
        tasks.where((t) => t.status == TaskStatus.missed).length;

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.settings.streaksEnabled) ...[
            _sectionTitle(context, 'Streaks'),
            FutureBuilder<CompletionStreaks>(
              future: _streakFuture,
              builder: (context, snapshot) {
                final streaks = snapshot.data ??
                    const CompletionStreaks(dailyStreak: 0, weeklyStreak: 0);
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: _streakBox(
                            context,
                            'Daily streak',
                            '${streaks.dailyStreak} days',
                            Icons.local_fire_department,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _streakBox(
                            context,
                            'Weekly streak',
                            '${streaks.weeklyStreak} weeks',
                            Icons.calendar_view_week,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
          _sectionTitle(context, 'Today'),
          _statRow(context, 'Total tasks', '${todayTasks.length}'),
          _statRow(
            context,
            'Completed',
            '${todayTasks.where((t) => t.isCompleted).length}',
          ),
          _statRow(
            context,
            'Skipped',
            '${countStatus(todayTasks, TaskStatus.skipped)}',
          ),
          _statRow(
            context,
            'Missed',
            '${todayTasks.where((t) => t.status == TaskStatus.missed).length}',
          ),
          _statRow(
            context,
            'Remaining',
            '${todayTasks.where((t) => t.isActive).length}',
          ),
          const Divider(),
          _sectionTitle(context, 'Last 7 days'),
          _statRow(context, 'Total tasks', '${weekTasks.length}'),
          _statRow(
            context,
            'Completed',
            '${weekTasks.where((t) => t.isCompleted).length}',
          ),
          _statRow(
            context,
            'Skipped',
            '${countStatus(weekTasks, TaskStatus.skipped)}',
          ),
          _statRow(
            context,
            'Missed',
            '${countStatus(weekTasks, TaskStatus.missed)}',
          ),
          _statRow(
            context,
            'Completion %',
            '${percent(weekTasks.where((t) => t.isCompleted).length, weekTasks.length)}%',
          ),
          const Divider(),
          _sectionTitle(context, 'This month'),
          _statRow(context, 'Total tasks', '${monthTasks.length}'),
          _statRow(
            context,
            'Completed',
            '${monthTasks.where((t) => t.isCompleted).length}',
          ),
          _statRow(
            context,
            'Skipped',
            '${countStatus(monthTasks, TaskStatus.skipped)}',
          ),
          _statRow(
            context,
            'Missed',
            '${countStatus(monthTasks, TaskStatus.missed)}',
          ),
          _statRow(
            context,
            'Completion %',
            '${percent(monthTasks.where((t) => t.isCompleted).length, monthTasks.length)}%',
          ),
          const Divider(),
          _sectionTitle(context, 'All time'),
          _statRow(context, 'Total tasks', '${tasks.length}'),
          _statRow(context, 'Completed', '$totalCompleted'),
          _statRow(context, 'Pending', '$totalPending'),
          _statRow(context, 'Skipped', '$totalSkipped'),
          _statRow(context, 'Missed', '$totalMissed'),
          _statRow(context, 'Archived', '$totalArchived'),
          const SizedBox(height: 8),
          Text(
            'Statistics are descriptive, not judgmental.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _streakBox(
    BuildContext context,
    String label,
    String value,
    IconData icon,
  ) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, color: theme.colorScheme.primary),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }

  Widget _statRow(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
