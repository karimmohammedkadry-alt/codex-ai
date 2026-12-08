import 'package:supabase_flutter/supabase_flutter.dart';

enum CodexProjectStatus { planned, active, onHold, completed, cancelled }
enum CodexProjectPriority { low, medium, high, urgent }

extension CodexProjectStatusValue on CodexProjectStatus {
  String get databaseValue => switch (this) {
        CodexProjectStatus.planned => 'planned',
        CodexProjectStatus.active => 'active',
        CodexProjectStatus.onHold => 'on_hold',
        CodexProjectStatus.completed => 'completed',
        CodexProjectStatus.cancelled => 'cancelled',
      };

  String get label => switch (this) {
        CodexProjectStatus.planned => 'مخطط',
        CodexProjectStatus.active => 'قيد التنفيذ',
        CodexProjectStatus.onHold => 'متوقف مؤقتًا',
        CodexProjectStatus.completed => 'مكتمل',
        CodexProjectStatus.cancelled => 'ملغي',
      };
}

extension CodexProjectPriorityValue on CodexProjectPriority {
  String get databaseValue => name;

  String get label => switch (this) {
        CodexProjectPriority.low => 'منخفضة',
        CodexProjectPriority.medium => 'متوسطة',
        CodexProjectPriority.high => 'عالية',
        CodexProjectPriority.urgent => 'عاجلة',
      };
}

class CodexProject {
  const CodexProject({
    required this.id,
    required this.name,
    required this.status,
    required this.priority,
    required this.ownerUid,
    required this.createdByUid,
    this.description,
    this.startDate,
    this.dueDate,
  });

  final String id;
  final String name;
  final String? description;
  final CodexProjectStatus status;
  final CodexProjectPriority priority;
  final DateTime? startDate;
  final DateTime? dueDate;
  final String ownerUid;
  final String createdByUid;

  factory CodexProject.fromMap(Map<String, dynamic> map) => CodexProject(
        id: map['id'] as String,
        name: map['name'] as String,
        description: map['description'] as String?,
        status: CodexProjectStatus.values.firstWhere(
          (value) => value.databaseValue == map['status'],
          orElse: () => CodexProjectStatus.planned,
        ),
        priority: CodexProjectPriority.values.firstWhere(
          (value) => value.databaseValue == map['priority'],
          orElse: () => CodexProjectPriority.medium,
        ),
        startDate: _parseDate(map['start_date']),
        dueDate: _parseDate(map['due_date']),
        ownerUid: map['owner_uid'] as String,
        createdByUid: map['created_by_uid'] as String,
      );

  static DateTime? _parseDate(dynamic value) =>
      value == null ? null : DateTime.tryParse(value as String);
}

class ProjectsRepository {
  ProjectsRepository(this._client);

  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw StateError('يجب تسجيل الدخول أولاً.');
    return id;
  }

  Future<List<CodexProject>> getProjects() async {
    final rows = await _client
        .from('projects')
        .select('id,name,description,status,priority,start_date,due_date,owner_uid,created_by_uid')
        .order('updated_at', ascending: false);
    return rows.map((row) => CodexProject.fromMap(row)).toList(growable: false);
  }

  Future<void> createProject({
    required String id,
    required String name,
    required String description,
    required CodexProjectStatus status,
    required CodexProjectPriority priority,
    DateTime? startDate,
    DateTime? dueDate,
  }) async {
    final uid = _uid;
    final cleanName = name.trim();
    if (cleanName.length < 2) {
      throw ArgumentError('اسم المشروع يجب أن يحتوي على حرفين على الأقل.');
    }
    if (startDate != null && dueDate != null && dueDate.isBefore(startDate)) {
      throw ArgumentError('تاريخ التسليم يجب ألا يسبق تاريخ البداية.');
    }

    await _client.from('projects').insert({
      'id': id,
      'name': cleanName,
      'description': description.trim().isEmpty ? null : description.trim(),
      'status': status.databaseValue,
      'priority': priority.databaseValue,
      'start_date': _dateOnly(startDate),
      'due_date': _dateOnly(dueDate),
      'owner_uid': uid,
      'created_by_uid': uid,
    });
  }

  Future<void> updateStatus(String projectId, CodexProjectStatus status) async {
    final updated = await _client.from('projects').update({
      'status': status.databaseValue,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', projectId).select('id').maybeSingle();
    if (updated == null) {
      throw StateError('المشروع غير متاح أو لا تملك صلاحية تعديله.');
    }
  }

  static String? _dateOnly(DateTime? value) => value == null
      ? null
      : '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}
