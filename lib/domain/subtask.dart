class Subtask {
  const Subtask({
    required this.id,
    required this.taskId,
    required this.title,
    this.isCompleted = false,
    this.createdAt,
  });

  final String id;
  final String taskId;
  final String title;
  final bool isCompleted;
  final DateTime? createdAt;

  Subtask copyWith({String? title, bool? isCompleted}) => Subtask(
        id: id,
        taskId: taskId,
        title: title ?? this.title,
        isCompleted: isCompleted ?? this.isCompleted,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'task_id': taskId,
        'title': title,
        'is_completed': isCompleted ? 1 : 0,
        'created_at':
            (createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)).toIso8601String(),
      };

  factory Subtask.fromMap(Map<String, Object?> map) => Subtask(
        id: map['id'] as String,
        taskId: (map['task_id'] as String?) ?? '',
        title: map['title'] as String,
        isCompleted: (map['is_completed'] as int?) == 1,
        createdAt: map['created_at'] != null
            ? DateTime.tryParse(map['created_at'] as String)
            : null,
      );
}
