import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/task_item.dart';

abstract interface class TasksRepository {
  Future<List<TaskItem>> getTasks();
  Future<void> saveTask(TaskItem task);
  Future<void> deleteTask(String id);
}

class SupabaseTasksRepository implements TasksRepository {
  SupabaseTasksRepository(this._client);
  final SupabaseClient _client;

  static const _selection =
      'id,title,description,status,priority,assigned_to_uid,created_by_uid,project_id,client_id,due_at,estimated_minutes,actual_minutes,clients!tasks_client_id_fkey(full_name)';

  @override
  Future<List<TaskItem>> getTasks() async {
    final rows = await _client.from('tasks').select(_selection).order('created_at', ascending: false);
    return rows.map(_fromMap).toList(growable: false);
  }

  @override
  Future<void> saveTask(TaskItem task) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('يجب تسجيل الدخول قبل حفظ المهمة.');
    final values = <String, dynamic>{
      'title': task.title.trim(),
      'description': _nullable(task.description),
      'status': task.status.databaseValue,
      'priority': task.priority.databaseValue,
      'project_id': task.projectId,
      'client_id': task.clientId.isEmpty ? null : task.clientId,
      'due_at': task.dueAt?.toUtc().toIso8601String(),
      'estimated_minutes': task.estimatedMinutes,
      'actual_minutes': task.actualMinutes,
      'completed_at': task.status == TaskStatus.done ? DateTime.now().toUtc().toIso8601String() : null,
    };

    if (task.createdByUid == null) {
      await _client.from('tasks').insert({
        'id': task.id,
        ...values,
        'created_by_uid': uid,
        'assigned_to_uid': task.assignedToUid ?? uid,
      });
      return;
    }

    final rows = await _client.from('tasks').update(values).eq('id', task.id).select('id');
    if (rows.isEmpty) {
      throw StateError('لم يتم تحديث المهمة. قد لا تكون مسندة إليك أو لا تملك الصلاحية.');
    }
  }

  @override
  Future<void> deleteTask(String id) async {
    final rows = await _client.from('tasks').delete().eq('id', id).select('id');
    if (rows.isEmpty) throw StateError('لم يتم حذف المهمة. تحتاج إلى صلاحية إدارة مهام الفريق.');
  }

  TaskItem _fromMap(Map<String, dynamic> row) {
    final relatedClient = row['clients'];
    final clientName = relatedClient is Map ? relatedClient['full_name']?.toString() ?? '' : '';
    final dueAt = row['due_at'];
    return TaskItem(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      status: TaskStatus.values.firstWhere((value) => value.databaseValue == row['status'], orElse: () => TaskStatus.todo),
      priority: TaskPriority.values.firstWhere((value) => value.databaseValue == row['priority'], orElse: () => TaskPriority.medium),
      dueAt: dueAt == null ? null : DateTime.parse(dueAt as String).toLocal(),
      clientId: row['client_id'] as String? ?? '',
      clientName: clientName,
      assignedToUid: row['assigned_to_uid'] as String?,
      createdByUid: row['created_by_uid'] as String?,
      projectId: row['project_id'] as String?,
      estimatedMinutes: row['estimated_minutes'] as int?,
      actualMinutes: row['actual_minutes'] as int?,
    );
  }

  String? _nullable(String value) => value.trim().isEmpty ? null : value.trim();
}
