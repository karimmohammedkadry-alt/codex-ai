import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/project.dart';

abstract interface class ProjectsRepository {
  Future<List<CodexProject>> getProjects();
  Future<void> saveProject(CodexProject project);
  Future<void> deleteProject(String id);
}

class SupabaseProjectsRepository implements ProjectsRepository {
  SupabaseProjectsRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<CodexProject>> getProjects() async {
    final rows = await _client
        .from('projects')
        .select('id,name,description,status,priority,start_date,due_date,owner_uid,created_by_uid')
        .order('created_at', ascending: false);
    return rows.map(_fromMap).toList(growable: false);
  }

  @override
  Future<void> saveProject(CodexProject project) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('يجب تسجيل الدخول قبل حفظ المشروع.');
    final values = <String, dynamic>{
      'name': project.name.trim(),
      'description': _nullable(project.description),
      'status': project.status.databaseValue,
      'priority': project.priority.databaseValue,
      'start_date': _date(project.startDate),
      'due_date': _date(project.dueDate),
    };
    if (project.createdByUid == null) {
      await _client.from('projects').insert({
        'id': project.id,
        ...values,
        'owner_uid': uid,
        'created_by_uid': uid,
      });
      return;
    }
    final rows = await _client.from('projects').update(values).eq('id', project.id).select('id');
    if (rows.isEmpty) {
      throw StateError('لم يتم تحديث المشروع. تحقق من صلاحياتك أو عضويتك في المشروع.');
    }
  }

  @override
  Future<void> deleteProject(String id) async {
    final rows = await _client.from('projects').delete().eq('id', id).select('id');
    if (rows.isEmpty) {
      throw StateError('لم يتم حذف المشروع. قد لا تملك صلاحية إدارته.');
    }
  }

  CodexProject _fromMap(Map<String, dynamic> row) => CodexProject(
    id: row['id'] as String,
    name: row['name'] as String? ?? '',
    description: row['description'] as String?,
    status: ProjectStatus.values.firstWhere(
      (value) => value.databaseValue == row['status'],
      orElse: () => ProjectStatus.planned,
    ),
    priority: ProjectPriority.values.firstWhere(
      (value) => value.databaseValue == row['priority'],
      orElse: () => ProjectPriority.medium,
    ),
    startDate: _parseDate(row['start_date']),
    dueDate: _parseDate(row['due_date']),
    ownerUid: row['owner_uid'] as String?,
    createdByUid: row['created_by_uid'] as String?,
  );

  DateTime? _parseDate(dynamic value) =>
      value == null ? null : DateTime.parse(value.toString());
  String? _date(DateTime? value) =>
      value == null ? null : '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  String? _nullable(String? value) =>
      value == null || value.trim().isEmpty ? null : value.trim();
}
