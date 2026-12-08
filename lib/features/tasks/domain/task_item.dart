enum TaskStatus { todo, inProgress, blocked, done, cancelled }
enum TaskPriority { low, medium, high, urgent }

class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.dueAt,
    this.clientId = '',
    this.clientName = '',
    this.assignedToUid,
    this.createdByUid,
    this.projectId,
    this.estimatedMinutes,
    this.actualMinutes,
  });

  final String id;
  final String title;
  final String description;
  final TaskStatus status;
  final TaskPriority priority;
  final DateTime dueAt;
  final String clientId;
  final String clientName;
  final String? assignedToUid;
  final String? createdByUid;
  final String? projectId;
  final int? estimatedMinutes;
  final int? actualMinutes;

  String get statusLabel => switch (status) {
    TaskStatus.todo => 'جديدة',
    TaskStatus.inProgress => 'جارية',
    TaskStatus.blocked => 'متوقفة',
    TaskStatus.done => 'مكتملة',
    TaskStatus.cancelled => 'ملغاة',
  };
  String get priorityLabel => switch (priority) {
    TaskPriority.low => 'منخفضة',
    TaskPriority.medium => 'متوسطة',
    TaskPriority.high => 'عالية',
    TaskPriority.urgent => 'عاجلة',
  };
}

extension TaskStatusDatabaseValue on TaskStatus {
  String get databaseValue => switch (this) {
    TaskStatus.todo => 'todo',
    TaskStatus.inProgress => 'in_progress',
    TaskStatus.blocked => 'blocked',
    TaskStatus.done => 'done',
    TaskStatus.cancelled => 'cancelled',
  };
}

extension TaskPriorityDatabaseValue on TaskPriority {
  String get databaseValue => switch (this) {
    TaskPriority.low => 'low',
    TaskPriority.medium => 'medium',
    TaskPriority.high => 'high',
    TaskPriority.urgent => 'urgent',
  };
}


/// Limits task visibility in the client UI. Backend RLS must enforce the same
/// boundary; this helper is not an authorization substitute.
List<TaskItem> tasksVisibleToUser({
  required Iterable<TaskItem> tasks,
  required String? userId,
  required bool canViewTeamTasks,
}) {
  if (canViewTeamTasks) return tasks.toList(growable: false);
  if (userId == null || userId.isEmpty) return const <TaskItem>[];
  return tasks.where((task) => task.assignedToUid == userId).toList(growable: false);
}
