import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/task_item.dart';

const _allowedOfflineStatuses = {
  'todo',
  'in_progress',
  'blocked',
  'done',
  'cancelled',
};

class OfflineTaskStatusOperation {
  const OfflineTaskStatusOperation({
    required this.ownerUid,
    required this.operationId,
    required this.taskId,
    required this.expectedUpdatedAt,
    required this.newStatus,
    required this.createdAt,
    this.state = 'pending',
    this.serverUpdatedAt,
  });

  final String ownerUid;
  final String operationId;
  final String taskId;
  final String expectedUpdatedAt;
  final String newStatus;
  final DateTime createdAt;
  final String state;
  final String? serverUpdatedAt;

  factory OfflineTaskStatusOperation.create({
    required String ownerUid,
    required String taskId,
    required DateTime expectedUpdatedAt,
    required TaskStatus newStatus,
  }) {
    if (ownerUid.isEmpty || taskId.isEmpty) {
      throw ArgumentError('A signed-in account and task are required.');
    }
    return OfflineTaskStatusOperation(
      ownerUid: ownerUid,
      operationId: _uuidV4(),
      taskId: taskId,
      expectedUpdatedAt: expectedUpdatedAt.toUtc().toIso8601String(),
      newStatus: newStatus.databaseValue,
      createdAt: DateTime.now().toUtc(),
    );
  }

  OfflineTaskStatusOperation asConflict(String currentUpdatedAt) =>
      OfflineTaskStatusOperation(
        ownerUid: ownerUid,
        operationId: operationId,
        taskId: taskId,
        expectedUpdatedAt: expectedUpdatedAt,
        newStatus: newStatus,
        createdAt: createdAt,
        state: 'conflict',
        serverUpdatedAt: currentUpdatedAt,
      );

  Map<String, dynamic> toJson() => {
        'owner_uid': ownerUid,
        'operation_id': operationId,
        'task_id': taskId,
        'expected_updated_at': expectedUpdatedAt,
        'new_status': newStatus,
        'created_at': createdAt.toUtc().toIso8601String(),
        'state': state,
        'server_updated_at': serverUpdatedAt,
      };

  factory OfflineTaskStatusOperation.fromJson(Map<String, dynamic> json) {
    final status = json['new_status'] as String?;
    final state = json['state'] as String? ?? 'pending';
    if (status == null || !_allowedOfflineStatuses.contains(status) ||
        (state != 'pending' && state != 'conflict')) {
      throw const FormatException('Unsupported offline task operation.');
    }
    return OfflineTaskStatusOperation(
      ownerUid: json['owner_uid'] as String,
      operationId: json['operation_id'] as String,
      taskId: json['task_id'] as String,
      expectedUpdatedAt: json['expected_updated_at'] as String,
      newStatus: status,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      state: state,
      serverUpdatedAt: json['server_updated_at'] as String?,
    );
  }
}

class OfflineTaskDashboardSnapshot {
  const OfflineTaskDashboardSnapshot({
    required this.summary,
    required this.tasks,
  });
  final Map<String, int> summary;
  final List<TaskItem> tasks;
}

/// A bounded encrypted per-user store. Mutation outbox records contain only
/// task IDs, status changes and version metadata. A separate bounded encrypted
/// snapshot stores task display fields for read-only offline viewing. Neither
/// payload is stored in plaintext or replayed as an offline business mutation.
class EncryptedTaskStatusOutbox {
  EncryptedTaskStatusOutbox({
    FlutterSecureStorage? storage,
    AesGcm? cipher,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _cipher = cipher ?? AesGcm.with256bits();

  static const int maxOperations = 100;
  static const int maxEncryptedPayloadBytes = 64 * 1024;
  static const int maxSnapshotTasks = 100;
  static const int maxSnapshotBytes = 64 * 1024;

  final FlutterSecureStorage _storage;
  final AesGcm _cipher;
  Future<void> _tail = Future<void>.value();

  String _queueKey(String uid) => 'codex.task.outbox.v1.$uid';
  String _snapshotKey(String uid) => 'codex.task.snapshot.v1.$uid';
  String _dashboardSnapshotKey(String uid) => 'codex.task.dashboard.v1.$uid';
  String _secretKey(String uid) => 'codex.task.outbox.key.v1.$uid';
  List<int> _aad(String uid) => utf8.encode('codex-task-outbox:$uid:v1');
  List<int> _snapshotAad(String uid) => utf8.encode('codex-task-snapshot:$uid:v1');
  List<int> _dashboardSnapshotAad(String uid) => utf8.encode('codex-task-dashboard:$uid:v1');

  Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<List<OfflineTaskStatusOperation>> read(String uid) =>
      _serialized(() => _readUnlocked(uid));

  /// Stores a bounded, encrypted, per-user read-only snapshot of recent tasks.
  /// Snapshot data is never sent to the server as an offline mutation.
  Future<void> writeTaskSnapshot(String uid, List<TaskItem> tasks) =>
      _serialized(() async {
        if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
        var selected = tasks.take(maxSnapshotTasks).toList(growable: false);
        late List<int> plaintext;
        while (true) {
          plaintext = utf8.encode(jsonEncode(
            selected.map(_taskSnapshotToJson).toList(growable: false),
          ));
          if (plaintext.length <= maxSnapshotBytes) break;
          if (selected.length <= 1) {
            throw StateError('Offline task snapshot exceeds its safe size limit.');
          }
          selected = selected.take((selected.length / 2).floor()).toList(growable: false);
        }
        final keyBytes = await _loadOrCreateKey(uid);
        final encrypted = await _cipher.encrypt(
          plaintext,
          secretKey: SecretKey(keyBytes),
          aad: _snapshotAad(uid),
        );
        await _storage.write(
          key: _snapshotKey(uid),
          value: jsonEncode({
            'version': 1,
            'nonce': base64Encode(encrypted.nonce),
            'cipher_text': base64Encode(encrypted.cipherText),
            'mac': base64Encode(encrypted.mac.bytes),
          }),
        );
      });

  /// Stores a bounded encrypted dashboard cache without replacing the
  /// richer task-workspace snapshot used by the full Tasks page.
  Future<void> writeDashboardSnapshot(
    String uid,
    Map<String, int> summary,
    List<TaskItem> recentTasks,
  ) => _serialized(() async {
        if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
        var selected = recentTasks.take(maxSnapshotTasks).toList(growable: false);
        late List<int> payload;
        while (true) {
          payload = utf8.encode(jsonEncode({
            'version': 1,
            'summary': summary,
            'tasks': selected.map(_taskSnapshotToJson).toList(growable: false),
          }));
          if (payload.length <= maxSnapshotBytes) break;
          if (selected.length <= 1) {
            throw StateError('Offline task dashboard snapshot exceeds its safe size limit.');
          }
          selected = selected.take((selected.length / 2).floor()).toList(growable: false);
        }
        final keyBytes = await _loadOrCreateKey(uid);
        final encrypted = await _cipher.encrypt(
          payload,
          secretKey: SecretKey(keyBytes),
          aad: _dashboardSnapshotAad(uid),
        );
        await _storage.write(
          key: _dashboardSnapshotKey(uid),
          value: jsonEncode({
            'version': 1,
            'nonce': base64Encode(encrypted.nonce),
            'cipher_text': base64Encode(encrypted.cipherText),
            'mac': base64Encode(encrypted.mac.bytes),
          }),
        );
      });

  Future<OfflineTaskDashboardSnapshot?> readDashboardSnapshot(String uid) =>
      _serialized(() async {
        if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
        final raw = await _storage.read(key: _dashboardSnapshotKey(uid));
        if (raw == null) return null;
        final storedKey = await _storage.read(key: _secretKey(uid));
        if (storedKey == null) {
          throw StateError('مفتاح تشفير ملخص المهام غير موجود؛ تم إيقاف القراءة لحماية البيانات.');
        }
        final envelope = jsonDecode(raw);
        if (envelope is! Map<String, dynamic> || envelope['version'] != 1) {
          throw const FormatException('Unsupported encrypted task dashboard format.');
        }
        final box = SecretBox(
          base64Decode(envelope['cipher_text'] as String),
          nonce: base64Decode(envelope['nonce'] as String),
          mac: Mac(base64Decode(envelope['mac'] as String)),
        );
        final plaintext = await _cipher.decrypt(
          box,
          secretKey: SecretKey(base64Decode(storedKey)),
          aad: _dashboardSnapshotAad(uid),
        );
        final decoded = jsonDecode(utf8.decode(plaintext));
        if (decoded is! Map<String, dynamic> || decoded['version'] != 1 ||
            decoded['summary'] is! Map || decoded['tasks'] is! List) {
          throw const FormatException('Invalid encrypted task dashboard payload.');
        }
        final rawSummary = Map<String, dynamic>.from(decoded['summary'] as Map);
        final summary = <String, int>{};
        for (final key in ['total', 'open', 'overdue']) {
          final value = rawSummary[key];
          if (value is! int || value < 0) {
            throw const FormatException('Invalid task dashboard summary value.');
          }
          summary[key] = value;
        }
        final tasks = (decoded['tasks'] as List)
            .map((item) => _taskSnapshotFromJson(Map<String, dynamic>.from(item as Map)))
            .toList(growable: false);
        return OfflineTaskDashboardSnapshot(summary: summary, tasks: tasks);
      });

  /// Returns the last encrypted task snapshot for this account, if available.
  /// Missing/corrupt keys fail closed; the method never creates a replacement
  /// key for an existing snapshot.
  Future<List<TaskItem>?> readTaskSnapshot(String uid) =>
      _serialized(() async {
        if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
        final raw = await _storage.read(key: _snapshotKey(uid));
        if (raw == null) return null;
        final storedKey = await _storage.read(key: _secretKey(uid));
        if (storedKey == null) {
          throw StateError('مفتاح تشفير نسخة المهام غير موجود؛ تم إيقاف القراءة لحماية البيانات.');
        }
        final envelope = jsonDecode(raw);
        if (envelope is! Map<String, dynamic> || envelope['version'] != 1) {
          throw const FormatException('Unsupported encrypted task snapshot format.');
        }
        final box = SecretBox(
          base64Decode(envelope['cipher_text'] as String),
          nonce: base64Decode(envelope['nonce'] as String),
          mac: Mac(base64Decode(envelope['mac'] as String)),
        );
        final plaintext = await _cipher.decrypt(
          box,
          secretKey: SecretKey(base64Decode(storedKey)),
          aad: _snapshotAad(uid),
        );
        final decoded = jsonDecode(utf8.decode(plaintext));
        if (decoded is! List) {
          throw const FormatException('Invalid encrypted task snapshot payload.');
        }
        return decoded
            .map((item) => _taskSnapshotFromJson(Map<String, dynamic>.from(item as Map)))
            .toList(growable: false);
      });

  Future<void> enqueue(OfflineTaskStatusOperation operation) =>
      _serialized(() async {
        _validateOwner(operation.ownerUid, operation);
        final items = await _readUnlocked(operation.ownerUid);
        final existingIndex = items.indexWhere(
          (item) => item.operationId == operation.operationId,
        );
        if (existingIndex >= 0) {
          final existing = items[existingIndex];
          if (existing.taskId != operation.taskId ||
              existing.expectedUpdatedAt != operation.expectedUpdatedAt ||
              existing.newStatus != operation.newStatus) {
            throw StateError('Offline operation ID was reused with a different payload.');
          }
          return;
        }
        if (items.length >= maxOperations) {
          throw StateError('قائمة المزامنة ممتلئة. اتصل بالإنترنت لمزامنة التغييرات أولاً.');
        }
        await _writeUnlocked(operation.ownerUid, [...items, operation]);
      });

  Future<void> remove(String uid, String operationId) =>
      _serialized(() async {
        final items = await _readUnlocked(uid);
        await _writeUnlocked(
          uid,
          items.where((item) => item.operationId != operationId).toList(),
        );
      });

  Future<void> markConflict(
    String uid,
    String operationId,
    String currentUpdatedAt,
  ) =>
      _serialized(() async {
        final items = await _readUnlocked(uid);
        final updated = items.map((item) {
          if (item.operationId != operationId) return item;
          return item.asConflict(currentUpdatedAt);
        }).toList(growable: false);
        await _writeUnlocked(uid, updated);
      });

  /// Rebase a user-confirmed conflict on the latest server version.
  /// The caller must explain that this reapplies the requested status.
  Future<OfflineTaskStatusOperation> rebaseConflict(
    String uid,
    String operationId,
  ) => _serialized(() async {
        final items = await _readUnlocked(uid);
        final matches = items.where((item) => item.operationId == operationId);
        if (matches.isEmpty) {
          throw StateError('لم يعد التعارض متاحًا لإعادة المحاولة.');
        }
        final conflict = matches.first;
        if (conflict.state != 'conflict' ||
            conflict.serverUpdatedAt == null) {
          throw StateError('لم يعد التعارض متاحًا لإعادة المحاولة.');
        }
        final status = TaskStatus.values.firstWhere(
          (value) => value.databaseValue == conflict.newStatus,
        );
        final replacement = OfflineTaskStatusOperation.create(
          ownerUid: uid,
          taskId: conflict.taskId,
          expectedUpdatedAt: DateTime.parse(conflict.serverUpdatedAt!).toUtc(),
          newStatus: status,
        );
        await _writeUnlocked(uid, [
          ...items.where((item) => item.operationId != operationId),
          replacement,
        ]);
        return replacement;
      });

  /// Deletes this user's encrypted queue, task snapshots and encryption key.
  /// Never call automatically on sign-out: unsynced work must not be discarded.
  /// Use only after explicit confirmation that the user wants to erase local work.
  Future<void> clearUser(String uid) => _serialized(() async {
        await _storage.delete(key: _queueKey(uid));
        await _storage.delete(key: _snapshotKey(uid));
        await _storage.delete(key: _dashboardSnapshotKey(uid));
        await _storage.delete(key: _secretKey(uid));
      });

  void _validateOwner(String uid, OfflineTaskStatusOperation operation) {
    if (uid.isEmpty || operation.ownerUid != uid ||
        !_allowedOfflineStatuses.contains(operation.newStatus) ||
        operation.state != 'pending') {
      throw ArgumentError('Invalid offline task operation scope.');
    }
  }

  Future<List<int>> _loadOrCreateKey(String uid) async {
    final stored = await _storage.read(key: _secretKey(uid));
    if (stored != null) {
      final bytes = base64Decode(stored);
      if (bytes.length != 32) {
        throw StateError('مفتاح تشفير بيانات المهام غير صالح؛ تم إيقاف العملية لحماية البيانات.');
      }
      return bytes;
    }

    // Never replace a missing key when encrypted records still exist; doing so
    // would make the previous queue/snapshot permanently unreadable.
    final existingQueue = await _storage.read(key: _queueKey(uid));
    final existingSnapshot = await _storage.read(key: _snapshotKey(uid));
    final existingDashboardSnapshot = await _storage.read(key: _dashboardSnapshotKey(uid));
    if (existingQueue != null || existingSnapshot != null || existingDashboardSnapshot != null) {
      throw StateError('مفتاح تشفير بيانات المهام مفقود؛ لن يتم إنشاء مفتاح بديل فوق بيانات موجودة.');
    }

    final generated = await _cipher.newSecretKey();
    final bytes = await generated.extractBytes();
    if (bytes.length != 32) {
      throw StateError('تعذر إنشاء مفتاح تشفير صالح لبيانات المهام.');
    }
    await _storage.write(key: _secretKey(uid), value: base64Encode(bytes));
    return bytes;
  }

  Future<List<OfflineTaskStatusOperation>> _readUnlocked(String uid) async {
    if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
    final raw = await _storage.read(key: _queueKey(uid));
    if (raw == null) return const [];

    final storedKey = await _storage.read(key: _secretKey(uid));
    if (storedKey == null) {
      throw StateError('مفتاح تشفير بيانات المزامنة غير موجود؛ تم إيقاف القراءة لحماية البيانات.');
    }

    final envelope = jsonDecode(raw);
    if (envelope is! Map<String, dynamic> || envelope['version'] != 1) {
      throw const FormatException('Unsupported encrypted task outbox format.');
    }
    final box = SecretBox(
      base64Decode(envelope['cipher_text'] as String),
      nonce: base64Decode(envelope['nonce'] as String),
      mac: Mac(base64Decode(envelope['mac'] as String)),
    );
    final plaintext = await _cipher.decrypt(
      box,
      secretKey: SecretKey(base64Decode(storedKey)),
      aad: _aad(uid),
    );
    final decoded = jsonDecode(utf8.decode(plaintext));
    if (decoded is! List) {
      throw const FormatException('Invalid encrypted task outbox payload.');
    }
    final items = decoded
        .map((item) => OfflineTaskStatusOperation.fromJson(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList(growable: false);
    if (items.any((item) => item.ownerUid != uid)) {
      throw StateError('Offline task outbox account scope mismatch.');
    }
    return items;
  }

  Future<void> _writeUnlocked(
    String uid,
    List<OfflineTaskStatusOperation> items,
  ) async {
    if (items.isEmpty) {
      await _storage.delete(key: _queueKey(uid));
      return;
    }
    final plaintext = utf8.encode(
      jsonEncode(items.map((item) => item.toJson()).toList(growable: false)),
    );
    if (plaintext.length > maxEncryptedPayloadBytes) {
      throw StateError('Offline task outbox exceeded its safe size limit.');
    }
    final keyBytes = await _loadOrCreateKey(uid);
    final encrypted = await _cipher.encrypt(
      plaintext,
      secretKey: SecretKey(keyBytes),
      aad: _aad(uid),
    );
    await _storage.write(
      key: _queueKey(uid),
      value: jsonEncode({
        'version': 1,
        'nonce': base64Encode(encrypted.nonce),
        'cipher_text': base64Encode(encrypted.cipherText),
        'mac': base64Encode(encrypted.mac.bytes),
      }),
    );
  }
}

Map<String, dynamic> _taskSnapshotToJson(TaskItem task) => {
      'id': task.id,
      'title': task.title,
      'description': task.description,
      'status': task.status.databaseValue,
      'priority': task.priority.databaseValue,
      'due_at': task.dueAt?.toUtc().toIso8601String(),
      'start_at': task.startAt?.toUtc().toIso8601String(),
      'client_id': task.clientId,
      'client_name': task.clientName,
      'assigned_to_uid': task.assignedToUid,
      'created_by_uid': task.createdByUid,
      'project_id': task.projectId,
      'project_name': task.projectName,
      'estimated_minutes': task.estimatedMinutes,
      'actual_minutes': task.actualMinutes,
      'updated_at': task.updatedAt?.toUtc().toIso8601String(),
    };

TaskItem _taskSnapshotFromJson(Map<String, dynamic> json) {
  final statusValue = json['status'];
  final priorityValue = json['priority'];
  if (statusValue is! String || priorityValue is! String) {
    throw const FormatException('Offline task snapshot omitted status or priority.');
  }
  TaskStatus? status;
  for (final candidate in TaskStatus.values) {
    if (candidate.databaseValue == statusValue) status = candidate;
  }
  TaskPriority? priority;
  for (final candidate in TaskPriority.values) {
    if (candidate.databaseValue == priorityValue) priority = candidate;
  }
  if (status == null || priority == null) {
    throw const FormatException('Offline task snapshot contains an unsupported status or priority.');
  }
  String requiredString(String key) {
    final value = json[key];
    if (value is! String) throw FormatException('Offline task snapshot field $key is invalid.');
    return value;
  }
  String? optionalString(String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String) throw FormatException('Offline task snapshot field $key is invalid.');
    return value;
  }
  DateTime? optionalDate(String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String) throw FormatException('Offline task snapshot field $key is invalid.');
    final parsed = DateTime.tryParse(value);
    if (parsed == null) throw FormatException('Offline task snapshot date $key is invalid.');
    return parsed.toUtc();
  }
  int? optionalInt(String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! int) throw FormatException('Offline task snapshot field $key is invalid.');
    return value;
  }

  return TaskItem(
    id: requiredString('id'),
    title: requiredString('title'),
    description: requiredString('description'),
    status: status,
    priority: priority,
    dueAt: optionalDate('due_at'),
    startAt: optionalDate('start_at'),
    clientId: requiredString('client_id'),
    clientName: requiredString('client_name'),
    assignedToUid: optionalString('assigned_to_uid'),
    createdByUid: optionalString('created_by_uid'),
    projectId: optionalString('project_id'),
    projectName: requiredString('project_name'),
    estimatedMinutes: optionalInt('estimated_minutes'),
    actualMinutes: optionalInt('actual_minutes'),
    updatedAt: optionalDate('updated_at'),
  );
}

class OfflineTaskSyncSummary {
  const OfflineTaskSyncSummary({
    required this.applied,
    required this.conflicts,
    required this.pending,
  });

  final int applied;
  final int conflicts;
  final int pending;
}

/// Replays only the allowlisted task-status operations through the
/// server-side idempotent RPC. It stops on transport/server errors so the
/// remaining encrypted operations stay queued for a later retry.
class OfflineTaskStatusSyncService {
  OfflineTaskStatusSyncService(this._client, this._outbox);

  final SupabaseClient _client;
  final EncryptedTaskStatusOutbox _outbox;
  Future<void> _syncTail = Future<void>.value();

  /// Serialize replays within this app instance. The same operation must not
  /// be submitted concurrently by the workspace-open, timer, and user-action
  /// paths, or a duplicate request could race its own task-version check.
  Future<OfflineTaskSyncSummary> syncPending() {
    final requestedUid = _client.auth.currentUser?.id;
    if (requestedUid == null) {
      return Future<OfflineTaskSyncSummary>.error(
        const AuthException('يجب تسجيل الدخول أولاً.'),
      );
    }
    final completer = Completer<OfflineTaskSyncSummary>();
    _syncTail = _syncTail.then((_) async {
      try {
        completer.complete(await _syncPendingUnlocked(requestedUid));
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  Future<OfflineTaskSyncSummary> _syncPendingUnlocked(String uid) async {
    var applied = 0;
    var conflicts = 0;
    final items = await _outbox.read(uid);

    for (final operation in items) {
      if (_client.auth.currentUser?.id != uid) {
        throw const AuthException('تغير الحساب أثناء المزامنة؛ سجّل الدخول للحساب الأصلي لإكمالها.');
      }
      if (operation.state == 'conflict') {
        conflicts++;
        continue;
      }

      dynamic result;
      try {
        result = await _client.rpc(
          'apply_codex_offline_task_status',
          params: {
            'p_operation_id': operation.operationId,
            'p_task_id': operation.taskId,
            'p_expected_updated_at': operation.expectedUpdatedAt,
            'p_new_status': operation.newStatus,
          },
        );
      } on PostgrestException catch (error) {
        // A structured database rejection is known not to be a successful
        // application. Remove only that rejected operation; transport failures
        // retain it for idempotent replay.
        if (error.code != null && error.code!.isNotEmpty) {
          await _outbox.remove(uid, operation.operationId);
        }
        rethrow;
      }

      if (result is! Map) {
        throw const FormatException('Invalid task sync response.');
      }
      final outcome = result['outcome'] as String?;
      if (outcome == 'applied') {
        await _outbox.remove(uid, operation.operationId);
        applied++;
      } else if (outcome == 'conflict') {
        final current = result['current_updated_at'] as String?;
        if (current == null) {
          throw const FormatException('Conflict response omitted the current task version.');
        }
        await _outbox.markConflict(uid, operation.operationId, current);
        conflicts++;
      } else {
        throw StateError('Unexpected task sync outcome.');
      }
    }

    final remaining = await _outbox.read(uid);
    return OfflineTaskSyncSummary(
      applied: applied,
      conflicts: conflicts,
      pending: remaining.where((item) => item.state == 'pending').length,
    );
  }
}

String _uuidV4() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
