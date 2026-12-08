import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/task_item.dart';
import 'tasks_repository.dart';

class SupabaseTasksRepository implements TasksRepository {
  SupabaseTasksRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<TaskItem>> getTasks() async {
    final rows = await _client.from('tasks').select().order('due_at', ascending: true);
    final clientIds = rows.map((r) => r['client_id']).whereType<String>().toSet().toList();
    final names = <String, String>{};
    if (clientIds.isNotEmpty) {
      final clientRows = await _client.from('clients').select('id,full_name').inFilter('id', clientIds);
      for (final row in clientRows) {
        names[row['id'] as String] = row['full_name'] as String? ?? '';
      }
    }
    return rows.map((row) => _fromRow(row, names[row['client_id']] ?? '')).toList(growable: false);
  }

  @override
  Future<void> saveTask(TaskItem task) async {
    final existing = await _client.from('tasks').select('id').eq('id', task.id).maybeSingle();
    final values = <String, dynamic>{
      'title': task.title.trim(),
      'description': _nullable(task.description),
      'status': task.status.databaseValue,
      'priority': task.priority.databaseValue,
      'due_at': task.dueAt.toUtc().toIso8601String(),
      'client_id': task.clientId.isEmpty ? null : task.clientId,
      'project_id': task.projectId,
      'assigned_to_uid': task.assignedToUid,
      'estimated_minutes': task.estimatedMinutes,
      'actual_minutes': task.actualMinutes,
      'completed_at': task.status == TaskStatus.done ? DateTime.now().toUtc().toIso8601String() : null,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (existing == null) {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) throw StateError('يجب تسجيل الدخول أولاً.');
      values['id'] = task.id;
      values['created_by_uid'] = uid;
      await _client.from('tasks').insert(values);
    } else {
      final updated = await _client.from('tasks').update(values).eq('id', task.id).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('المهمة غير متاحة أو لا تملك صلاحية تعديلها.');
      }
    }
  }

  @override
  Future<void> deleteTask(String id) async {
    final deleted = await _client.from('tasks').delete().eq('id', id).select('id').maybeSingle();
    if (deleted == null) {
      throw StateError('المهمة غير متاحة أو لا تملك صلاحية حذفها.');
    }
  }

  TaskItem _fromRow(Map<String, dynamic> row, String clientName) => TaskItem(
    id: row['id'] as String,
    title: row['title'] as String? ?? '',
    description: row['description'] as String? ?? '',
    status: _status(row['status'] as String?),
    priority: _priority(row['priority'] as String?),
    dueAt: DateTime.parse(row['due_at'] as String).toLocal(),
    clientId: row['client_id'] as String? ?? '',
    clientName: clientName,
    assignedToUid: row['assigned_to_uid'] as String?,
    createdByUid: row['created_by_uid'] as String?,
    projectId: row['project_id'] as String?,
    estimatedMinutes: row['estimated_minutes'] as int?,
    actualMinutes: row['actual_minutes'] as int?,
  );
  TaskStatus _status(String? value) => switch (value) {
    'in_progress' => TaskStatus.inProgress,
    'blocked' => TaskStatus.blocked,
    'done' => TaskStatus.done,
    'cancelled' => TaskStatus.cancelled,
    _ => TaskStatus.todo,
  };
  TaskPriority _priority(String? value) => switch (value) {
    'low' => TaskPriority.low,
    'high' => TaskPriority.high,
    'urgent' => TaskPriority.urgent,
    _ => TaskPriority.medium,
  };
  String? _nullable(String value) => value.trim().isEmpty ? null : value.trim();
}
