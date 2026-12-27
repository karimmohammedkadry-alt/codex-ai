import 'package:supabase_flutter/supabase_flutter.dart';
import '../../tasks/domain/task_item.dart';

class CodexNotification {
  const CodexNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.relatedEntityId,
    required this.createdAt,
    this.readAt,
    this.relatedEntityType,
  });
  final String id;
  final String title;
  final String body;
  final String category;
  final String? relatedEntityId;
  final String? relatedEntityType;
  final DateTime createdAt;
  final DateTime? readAt;
  bool get isRead => readAt != null;

  CodexNotification copyWithReadAt(DateTime value) => CodexNotification(
        id: id,
        title: title,
        body: body,
        category: category,
        relatedEntityId: relatedEntityId,
        relatedEntityType: relatedEntityType,
        createdAt: createdAt,
        readAt: value,
      );
}

class NotificationsRepository {
  NotificationsRepository(this._client);
  final SupabaseClient _client;

  Future<List<CodexNotification>> syncTaskNotices(List<TaskItem> tasks) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    final now = DateTime.now();
    final notices = <Map<String, dynamic>>[];
    final overdueIds = <String>[];
    final dueSoonIds = <String>[];
    final inactiveIds = <String>[];

    for (final task in tasks) {
      if (task.status == TaskStatus.done || task.status == TaskStatus.cancelled) {
        inactiveIds.add(task.id);
        continue;
      }
      final dueAt = task.dueAt;
      if (dueAt == null) {
        inactiveIds.add(task.id);
        continue;
      }
      final overdue = dueAt.isBefore(now);
      final dueSoon = !overdue &&
          dueAt.difference(now) <= const Duration(hours: 24);
      if (overdue) {
        overdueIds.add(task.id);
      } else if (dueSoon) {
        dueSoonIds.add(task.id);
      } else {
        inactiveIds.add(task.id);
      }
      if (!overdue && !dueSoon) continue;
      final category = overdue ? 'task_overdue' : 'task_due_soon';
      notices.add({
        'recipient_uid': uid,
        'title': overdue ? 'مهمة متأخرة' : 'موعد تسليم قريب',
        'body': overdue
            ? 'موعد «' + task.title + '» فات بالفعل'
            : 'مهمة «' + task.title + '» موعدها خلال 24 ساعة',
        'category': category,
        'related_entity_type': 'task',
        'related_entity_id': task.id,
      });
    }

    final readAt = now.toUtc().toIso8601String();
    Future<void> retire(String category, List<String> ids) async {
      if (ids.isEmpty) return;
      await _client.from('notifications')
          .update({'read_at': readAt})
          .eq('recipient_uid', uid)
          .eq('category', category)
          .inFilter('related_entity_id', ids);
    }

    // Keep only the currently relevant due-state notice unread for visible tasks.
    await retire('task_due_soon', overdueIds);
    await retire('task_overdue', dueSoonIds);
    await retire('task_due_soon', inactiveIds);
    await retire('task_overdue', inactiveIds);

    if (notices.isNotEmpty) {
      await _client.from('notifications').upsert(
        notices,
        onConflict: 'recipient_uid,category,related_entity_id',
        ignoreDuplicates: true,
      );
    }

    return fetchNotifications();
  }

  Future<List<CodexNotification>> fetchNotifications({
    int offset = 0,
    int limit = 100,
    DateTime? beforeCreatedAt,
    String? beforeId,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    if ((beforeCreatedAt == null) != (beforeId == null)) {
      throw ArgumentError('Both notification cursor fields must be provided together.');
    }

    var query = _client.from('notifications')
        .select('id,title,body,category,related_entity_id,related_entity_type,read_at,created_at')
        .eq('recipient_uid', uid);
    if (beforeCreatedAt != null && beforeId != null) {
      final timestamp = beforeCreatedAt.toUtc().toIso8601String();
      query = query.or(
        'created_at.lt.$timestamp,and(created_at.eq.$timestamp,id.lt.$beforeId)',
      );
    }

    final start = beforeCreatedAt == null ? offset : 0;
    final rows = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(start, start + limit - 1);

    return rows
        .map((row) => CodexNotification(
          id: row['id'] as String,
          title: row['title'] as String? ?? '',
          body: row['body'] as String? ?? '',
          category: row['category'] as String? ?? 'general',
          relatedEntityId: row['related_entity_id'] as String?,
          relatedEntityType: row['related_entity_type'] as String?,
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ?? DateTime.now(),
          readAt: DateTime.tryParse(row['read_at'] as String? ?? ''),
        ))
        .toList();
  }

  Future<void> markRead(String id) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    final updated = await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_uid', uid)
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (updated == null) {
      throw StateError('Notification was not updated; it may no longer exist or access was denied.');
    }
  }

  Future<void> markAllRead() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_uid', uid)
        .isFilter('read_at', null);
  }
}

/// Routes a notification to the module that owns its related record.
/// Unknown notification types remain in the notification center.
String? notificationRouteFor(CodexNotification item) {
  final id = item.relatedEntityId;
  switch (item.relatedEntityType) {
    case 'client':
      return id == null ? '/clients' : '/clients/${Uri.encodeComponent(id)}';
    case 'project':
      return '/projects';
    case 'task':
      return id == null
          ? '/tasks'
          : '/tasks?taskId=${Uri.encodeQueryComponent(id)}';
    case 'payment':
    case 'invoice':
      return '/invoices';
    case 'contract':
      return '/contracts';
    case 'knowledge_article':
      return '/knowledge';
    case 'social_post':
      return '/social';
    case null:
      if (item.category == 'task_due_soon' ||
          item.category == 'task_overdue') return '/tasks';
      if (item.category == 'automation') return '/automation';
      return null;
    default:
      return null;
  }
}
