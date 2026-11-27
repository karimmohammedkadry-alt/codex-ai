class CodexProject {
  const CodexProject({
    required this.id,
    required this.name,
    this.description,
    this.status = ProjectStatus.planned,
    this.priority = ProjectPriority.medium,
    this.startDate,
    this.dueDate,
    this.ownerUid,
    this.createdByUid,
  });

  final String id;
  final String name;
  final String? description;
  final ProjectStatus status;
  final ProjectPriority priority;
  final DateTime? startDate;
  final DateTime? dueDate;
  final String? ownerUid;
  final String? createdByUid;

  CodexProject copyWith({
    String? name,
    String? description,
    ProjectStatus? status,
    ProjectPriority? priority,
    DateTime? startDate,
    DateTime? dueDate,
  }) => CodexProject(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
    status: status ?? this.status,
    priority: priority ?? this.priority,
    startDate: startDate ?? this.startDate,
    dueDate: dueDate ?? this.dueDate,
    ownerUid: ownerUid,
    createdByUid: createdByUid,
  );
}

enum ProjectStatus {
  planned('planned', 'مخطط'),
  active('active', 'نشط'),
  onHold('on_hold', 'متوقف مؤقتًا'),
  completed('completed', 'مكتمل'),
  cancelled('cancelled', 'ملغي');

  const ProjectStatus(this.databaseValue, this.label);
  final String databaseValue;
  final String label;
}

enum ProjectPriority {
  low('low', 'منخفضة'),
  medium('medium', 'متوسطة'),
  high('high', 'عالية'),
  urgent('urgent', 'عاجلة');

  const ProjectPriority(this.databaseValue, this.label);
  final String databaseValue;
  final String label;
}
