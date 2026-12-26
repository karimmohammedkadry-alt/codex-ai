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
    this.projectName = '',
    this.startAt,
    this.estimatedMinutes,
    this.actualMinutes,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final TaskStatus status;
  final TaskPriority priority;
  final DateTime? dueAt;
  final String clientId;
  final String clientName;
  final String? assignedToUid;
  final String? createdByUid;
  final String? projectId;
  final String projectName;
  final DateTime? startAt;
  final int? estimatedMinutes;
  final int? actualMinutes;
  final DateTime? updatedAt;

  TaskItem withServerMetadata({String? creatorUid, DateTime? serverUpdatedAt}) => TaskItem(
        id: id,
        title: title,
        description: description,
        status: status,
        priority: priority,
        dueAt: dueAt,
        clientId: clientId,
        clientName: clientName,
        assignedToUid: assignedToUid,
        createdByUid: creatorUid ?? createdByUid,
        projectId: projectId,
        projectName: projectName,
        startAt: startAt,
        estimatedMinutes: estimatedMinutes,
        actualMinutes: actualMinutes,
        updatedAt: serverUpdatedAt ?? updatedAt,
      );

  TaskItem withStatus(TaskStatus value) => TaskItem(
        id: id,
        title: title,
        description: description,
        status: value,
        priority: priority,
        dueAt: dueAt,
        clientId: clientId,
        clientName: clientName,
        assignedToUid: assignedToUid,
        createdByUid: createdByUid,
        projectId: projectId,
        projectName: projectName,
        startAt: startAt,
        estimatedMinutes: estimatedMinutes,
        actualMinutes: actualMinutes,
        updatedAt: updatedAt,
      );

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
