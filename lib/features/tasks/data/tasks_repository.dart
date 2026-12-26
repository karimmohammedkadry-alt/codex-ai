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
    const pageSize = 500;
    final rows = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await _client.from('tasks').select(
        'id,title,description,status,priority,assigned_to_uid,created_by_uid,project_id,client_id,start_at,due_at,estimated_minutes,actual_minutes,updated_at',
      ).order('due_at', ascending: true, nullsFirst: false)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }

    // Keep relationship lookups bounded as well; large IN filters can exceed
    // request limits even when the primary task query is paginated.
    const relationBatchSize = 200;
    const maxConcurrentBatches = 4;

    Future<Map<String, String>> loadNames({
      required List<String> ids,
      required String table,
      required String columns,
      required String idColumn,
      required String nameColumn,
    }) async {
      final result = <String, String>{};
      final batches = <List<String>>[];
      for (var i = 0; i < ids.length; i += relationBatchSize) {
        batches.add(ids.skip(i).take(relationBatchSize).toList());
      }
      for (var offset = 0; offset < batches.length; offset += maxConcurrentBatches) {
        final loaded = await Future.wait(
          batches.skip(offset).take(maxConcurrentBatches).map((batch) async {
            try {
              return await _client.from(table).select(columns).inFilter(idColumn, batch);
            } catch (_) {
              // Optional labels must never make the task list unavailable.
              return const <dynamic>[];
            }
          }),
        );
        for (final page in loaded) {
          for (final row in page) {
            result[row[idColumn] as String] = row[nameColumn] as String? ?? '';
          }
        }
      }
      return result;
    }

    final clientIds = rows.map((r) => r['client_id']).whereType<String>().toSet().toList();
    final projectIds = rows.map((r) => r['project_id']).whereType<String>().toSet().toList();
    final relationResults = await Future.wait([
      loadNames(
        ids: clientIds,
        table: 'clients',
        columns: 'id,full_name',
        idColumn: 'id',
        nameColumn: 'full_name',
      ),
      loadNames(
        ids: projectIds,
        table: 'projects',
        columns: 'id,name',
        idColumn: 'id',
        nameColumn: 'name',
      ),
    ]);
    final names = relationResults[0];
    final projectNames = relationResults[1];

    return rows.map((row) => TaskItem(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      status: _taskStatus(row['status'] as String?),
      priority: _taskPriority(row['priority'] as String?),
      startAt: DateTime.tryParse(row['start_at'] as String? ?? ''),
      dueAt: DateTime.tryParse(row['due_at'] as String? ?? ''),
      clientId: row['client_id'] as String? ?? '',
      clientName: names[row['client_id']] ?? '',
      assignedToUid: row['assigned_to_uid'] as String?,
      createdByUid: row['created_by_uid'] as String?,
      projectId: row['project_id'] as String?,
      projectName: projectNames[row['project_id']] ?? '',
      estimatedMinutes: row['estimated_minutes'] as int?,
      actualMinutes: row['actual_minutes'] as int?,
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '')?.toUtc(),
    )).toList();
  }

  @override
  Future<void> saveTask(TaskItem task) async {
    if (task.createdByUid == null &&
        (task.status == TaskStatus.inProgress || task.status == TaskStatus.done)) {
      await _validateTaskDependencies(task);
    }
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
      'due_at': task.dueAt?.toUtc().toIso8601String(),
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
      // Existing task status changes must use the idempotent status RPC.
      // General edits are deliberately unable to bypass dependency/version guards.
      values.remove('status');
      values.remove('completed_at');
      await _client.from('tasks').update(values).eq('id', task.id);
    }
  }

  Future<void> _validateTaskDependencies(TaskItem task) async {
    final rows = await _client
        .from('task_dependencies')
        .select('depends_on_task_id,dependency_type,lag_minutes')
        .eq('task_id', task.id);
    if (rows.isEmpty) return;

    final dependencyRows = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    final ids = dependencyRows
        .map((row) => row['depends_on_task_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    if (ids.length != dependencyRows.length) {
      throw StateError('تعذر قراءة كل متطلبات المهمة؛ لم يتم تغيير حالتها.');
    }

    final predecessors = await _client
        .from('tasks')
        .select('id,title,status,started_at,completed_at')
        .inFilter('id', ids);
    final byId = <String, Map<String, dynamic>>{
      for (final row in predecessors)
        row['id'] as String: Map<String, dynamic>.from(row),
    };
    if (byId.length != ids.length) {
      throw StateError('لا يمكن التحقق من جميع المهام السابقة بسبب الصلاحيات أو نقص البيانات.');
    }

    final now = DateTime.now().toUtc();
    final failures = <String>[];
    for (final dependency in dependencyRows) {
      final id = dependency['depends_on_task_id'] as String;
      final predecessor = byId[id]!;
      final title = (predecessor['title'] as String?)?.trim().isNotEmpty == true
          ? predecessor['title'] as String
          : 'مهمة سابقة';
      final type = dependency['dependency_type'] as String? ?? 'finish_to_start';
      final lag = dependency['lag_minutes'] as int? ?? 0;
      final predecessorStatus = predecessor['status'] as String? ?? 'todo';
      final predecessorStart = DateTime.tryParse(predecessor['started_at'] as String? ?? '')?.toUtc();
      final predecessorFinish = DateTime.tryParse(predecessor['completed_at'] as String? ?? '')?.toUtc();
      final lagDuration = Duration(minutes: lag);
      var satisfied = true;

      switch (type) {
        case 'finish_to_start':
          satisfied = predecessorStatus == 'done' &&
              (lag == 0 || (predecessorFinish != null && !now.isBefore(predecessorFinish.add(lagDuration))));
          break;
        case 'start_to_start':
          // Use the recorded actual start time, never the planned start_at date.
          satisfied = predecessorStart != null &&
              !now.isBefore(predecessorStart.add(lagDuration));
          break;
        case 'finish_to_finish':
          if (task.status == TaskStatus.done) {
            satisfied = predecessorStatus == 'done' &&
                (lag == 0 || (predecessorFinish != null && !now.isBefore(predecessorFinish.add(lagDuration))));
          }
          break;
        case 'start_to_finish':
          if (task.status == TaskStatus.done) {
            satisfied = predecessorStart != null &&
                !now.isBefore(predecessorStart.add(lagDuration));
          }
          break;
        default:
          satisfied = false;
      }

      if (!satisfied) failures.add(title);
    }

    if (failures.isNotEmpty) {
      final uniqueTitles = failures.toSet().join('، ');
      throw StateError(
        task.status == TaskStatus.done
            ? 'لا يمكن إكمال المهمة قبل استيفاء الاعتماد على: $uniqueTitles'
            : 'لا يمكن بدء المهمة قبل استيفاء الاعتماد على: $uniqueTitles',
      );
    }
  }

  @override
  Future<void> deleteTask(String id) async {
    final deleted = await _client.from('tasks').delete()
        .eq('id', id).select('id').maybeSingle();
    if (deleted == null) {
      throw StateError('لم يتم حذف المهمة؛ ربما لم تعد موجودة أو لا تملك صلاحية إدارة مهام الفريق.');
    }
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
