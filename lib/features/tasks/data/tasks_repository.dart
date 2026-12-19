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

  @override
  Future<List<TaskItem>> getTasks() async {
    final rows = await _client.from('tasks').select(
      'id,title,description,status,priority,assigned_to_uid,created_by_uid,project_id,client_id,start_at,due_at,estimated_minutes,actual_minutes',
    ).order('due_at', ascending: true);
    final clientIds = rows.map((r) => r['client_id']).whereType<String>().toSet().toList();
    final names = <String, String>{};
    if (clientIds.isNotEmpty) {
      final clients = await _client.from('clients').select('id,full_name').inFilter('id', clientIds);
      for (final row in clients) { names[row['id'] as String] = row['full_name'] as String? ?? ''; }
    }
    final projectIds = rows.map((r) => r['project_id']).whereType<String>().toSet().toList();
    final projectNames = <String, String>{};
    if (projectIds.isNotEmpty) {
      try {
        final projects = await _client.from('projects').select('id,name').inFilter('id', projectIds);
        for (final row in projects) { projectNames[row['id'] as String] = row['name'] as String? ?? ''; }
      } catch (_) {
        // Task visibility does not imply project-directory visibility.
      }
    }
    return rows.map((row) => TaskItem(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      status: _taskStatus(row['status'] as String?),
      priority: _taskPriority(row['priority'] as String?),
      startAt: DateTime.tryParse(row['start_at'] as String? ?? ''),
      dueAt: DateTime.tryParse(row['due_at'] as String? ?? '') ?? DateTime.now(),
      clientId: row['client_id'] as String? ?? '',
      clientName: names[row['client_id']] ?? '',
      assignedToUid: row['assigned_to_uid'] as String?,
      createdByUid: row['created_by_uid'] as String?,
      projectId: row['project_id'] as String?,
      projectName: projectNames[row['project_id']] ?? '',
      estimatedMinutes: row['estimated_minutes'] as int?,
      actualMinutes: row['actual_minutes'] as int?,
    )).toList();
  }

  @override
  Future<void> saveTask(TaskItem task) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    final values = <String, dynamic>{
      'title': task.title.trim(),
      'description': task.description.trim().isEmpty ? null : task.description.trim(),
      'status': task.status.databaseValue,
      'priority': task.priority.databaseValue,
      'assigned_to_uid': task.assignedToUid ?? uid,
      'project_id': task.projectId,
      'client_id': task.clientId.isEmpty ? null : task.clientId,
      'start_at': task.startAt?.toUtc().toIso8601String(),
      'due_at': task.dueAt.toUtc().toIso8601String(),
      'completed_at': task.status == TaskStatus.done ? DateTime.now().toUtc().toIso8601String() : null,
      'estimated_minutes': task.estimatedMinutes,
      'actual_minutes': task.actualMinutes,
    };
    if (task.createdByUid == null) {
      await _client.from('tasks').insert({
        'id': task.id,
        ...values,
        'created_by_uid': uid,
      });
    } else {
      await _client.from('tasks').update(values).eq('id', task.id);
    }
  }

  @override
  Future<void> deleteTask(String id) async {
    await _client.from('tasks').delete().eq('id', id);
  }
}

class DemoTasksRepository implements TasksRepository {
  final List<TaskItem> _items = [];
  @override
  Future<List<TaskItem>> getTasks() async => List.unmodifiable(_items);
  @override
  Future<void> saveTask(TaskItem task) async {
    final i = _items.indexWhere((x) => x.id == task.id);
    if (i < 0) { _items.add(task); } else { _items[i] = task; }
  }
  @override
  Future<void> deleteTask(String id) async => _items.removeWhere((x) => x.id == id);
}

TaskStatus _taskStatus(String? value) => switch (value) {
  'in_progress' => TaskStatus.inProgress,
  'blocked' => TaskStatus.blocked,
  'done' => TaskStatus.done,
  'cancelled' => TaskStatus.cancelled,
  _ => TaskStatus.todo,
};
TaskPriority _taskPriority(String? value) => switch (value) {
  'low' => TaskPriority.low,
  'high' => TaskPriority.high,
  'urgent' => TaskPriority.urgent,
  _ => TaskPriority.medium,
};
