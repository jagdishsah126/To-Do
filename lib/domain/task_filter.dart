import 'package:personal_todo/domain/enums.dart';
import 'package:personal_todo/domain/task.dart';

const String noCategoryFilter = '__none__';

enum TaskStatusFilter {
  all,
  active,
  completed,
  missed,
  skipped,
  overdue,
  archived,
  recurring;

  String get label => switch (this) {
        TaskStatusFilter.all => 'All',
        TaskStatusFilter.active => 'Active',
        TaskStatusFilter.completed => 'Completed',
        TaskStatusFilter.missed => 'Missed',
        TaskStatusFilter.skipped => 'Skipped',
        TaskStatusFilter.overdue => 'Overdue',
        TaskStatusFilter.archived => 'Archived',
        TaskStatusFilter.recurring => 'Recurring',
      };

  bool matches(Task task, DateTime now) => switch (this) {
        TaskStatusFilter.all => true,
        TaskStatusFilter.active => task.isActive,
        TaskStatusFilter.completed => task.isCompleted,
        TaskStatusFilter.missed => task.status == TaskStatus.missed,
        TaskStatusFilter.skipped => task.status == TaskStatus.skipped,
        TaskStatusFilter.overdue =>
          task.isActive && task.scheduledAt.isBefore(now),
        TaskStatusFilter.archived => task.isArchived,
        TaskStatusFilter.recurring => task.isRecurring,
      };
}

enum TaskSortOption {
  dateAsc,
  dateDesc,
  priorityDesc,
  priorityAsc,
  createdNewest,
  updatedNewest,
  status,
  titleAsc;

  String get label => switch (this) {
        TaskSortOption.dateAsc => 'Date (soonest)',
        TaskSortOption.dateDesc => 'Date (latest)',
        TaskSortOption.priorityDesc => 'Priority (highest)',
        TaskSortOption.priorityAsc => 'Priority (lowest)',
        TaskSortOption.createdNewest => 'Created (newest)',
        TaskSortOption.updatedNewest => 'Updated (newest)',
        TaskSortOption.status => 'Completion status',
        TaskSortOption.titleAsc => 'Title (A-Z)',
      };
}

/// Combined filter + sorter for task lists.
class TaskFilter {
  const TaskFilter({
    this.status = TaskStatusFilter.all,
    this.priority,
    this.categoryId,
    this.tagId,
    this.recurring,
    this.sort = TaskSortOption.dateAsc,
  });

  final TaskStatusFilter status;
  final TaskPriority? priority;

  /// Category id, [noCategoryFilter] for uncategorized, or null for any.
  final String? categoryId;
  final String? tagId;

  /// null = any, true = recurring only, false = non-recurring only.
  final bool? recurring;
  final TaskSortOption sort;

  bool get hasFilters =>
      status != TaskStatusFilter.all ||
      priority != null ||
      categoryId != null ||
      tagId != null ||
      recurring != null;

  int get activeFilterCount {
    var count = 0;
    if (status != TaskStatusFilter.all) count++;
    if (priority != null) count++;
    if (categoryId != null) count++;
    if (tagId != null) count++;
    if (recurring != null) count++;
    return count;
  }

  TaskFilter copyWith({
    TaskStatusFilter? status,
    TaskPriority? priority,
    bool clearPriority = false,
    String? categoryId,
    bool clearCategory = false,
    String? tagId,
    bool clearTag = false,
    bool? recurring,
    bool clearRecurring = false,
    TaskSortOption? sort,
  }) {
    return TaskFilter(
      status: status ?? this.status,
      priority: clearPriority ? null : (priority ?? this.priority),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      tagId: clearTag ? null : (tagId ?? this.tagId),
      recurring: clearRecurring ? null : (recurring ?? this.recurring),
      sort: sort ?? this.sort,
    );
  }

  List<Task> apply(
    List<Task> tasks, {
    Map<String, Set<String>> taskTagIds = const {},
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final result = tasks.where((task) {
      if (!status.matches(task, current)) return false;
      if (priority != null && task.priority != priority) return false;
      if (categoryId != null) {
        if (categoryId == noCategoryFilter) {
          if (task.categoryId != null) return false;
        } else if (task.categoryId != categoryId) {
          return false;
        }
      }
      if (tagId != null && !(taskTagIds[task.id]?.contains(tagId) ?? false)) {
        return false;
      }
      if (recurring != null && task.isRecurring != recurring) return false;
      return true;
    }).toList();

    result.sort((a, b) {
      switch (sort) {
        case TaskSortOption.dateAsc:
          return a.scheduledAt.compareTo(b.scheduledAt);
        case TaskSortOption.dateDesc:
          return b.scheduledAt.compareTo(a.scheduledAt);
        case TaskSortOption.priorityDesc:
          final p = b.priority.index.compareTo(a.priority.index);
          return p != 0 ? p : a.scheduledAt.compareTo(b.scheduledAt);
        case TaskSortOption.priorityAsc:
          final p = a.priority.index.compareTo(b.priority.index);
          return p != 0 ? p : a.scheduledAt.compareTo(b.scheduledAt);
        case TaskSortOption.createdNewest:
          return b.createdAt.compareTo(a.createdAt);
        case TaskSortOption.updatedNewest:
          return b.updatedAt.compareTo(a.updatedAt);
        case TaskSortOption.status:
          final c = a.isCompleted == b.isCompleted
              ? 0
              : (a.isCompleted ? 1 : -1);
          return c != 0 ? c : a.scheduledAt.compareTo(b.scheduledAt);
        case TaskSortOption.titleAsc:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      }
    });
    return result;
  }
}
