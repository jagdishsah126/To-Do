import 'package:personal_todo/domain/task.dart';

/// Small value type describing a task-tag relationship for snapshots/backups.
class TaskTagLink {
  const TaskTagLink({required this.taskId, required this.tagId});

  final String taskId;
  final String tagId;

  Map<String, Object?> toMap() => {'task_id': taskId, 'tag_id': tagId};

  factory TaskTagLink.fromMap(Map<String, Object?> map) => TaskTagLink(
        taskId: map['task_id'] as String,
        tagId: map['tag_id'] as String,
      );
}

/// Small value type describing a task dependency relationship.
class TaskDependency {
  const TaskDependency({required this.taskId, required this.dependsOnTaskId});

  final String taskId;
  final String dependsOnTaskId;

  Map<String, Object?> toMap() => {
        'task_id': taskId,
        'depends_on_task_id': dependsOnTaskId,
      };

  factory TaskDependency.fromMap(Map<String, Object?> map) => TaskDependency(
        taskId: map['task_id'] as String,
        dependsOnTaskId: map['depends_on_task_id'] as String,
      );
}

/// Task plus its related entities, used by the detail view.
class TaskDetails {
  const TaskDetails({required this.task});

  final Task task;
}

/// Completed/total subtask counts shown on task tiles.
class SubtaskProgress {
  const SubtaskProgress({required this.done, required this.total});

  final int done;
  final int total;
}
