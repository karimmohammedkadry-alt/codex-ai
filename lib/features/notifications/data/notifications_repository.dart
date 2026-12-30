import 'package:supabase_flutter/supabase_flutter.dart';
import '../../tasks/domain/task_item.dart';

class CodexNotification {
  const CodexNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.relatedEntityId,
    this.relatedEntityType,
    required this.createdAt,
    this.readAt,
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
      if (!task.hasDueDate ||
          task.status == TaskStatus.done ||
          task.status == TaskStatus.cancelled) {
        inactiveIds.add(task.id);
        continue;
      }
      final overdue = task.dueAt.isBefore(now);
      final dueSoon = !overdue && task.dueAt.difference(now) <= const Duration(hours: 24);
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
          .eq('is_active', true)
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
      );
    }

    return fetchNotifications();
  }

  Future<List<CodexNotification>> fetchNotifications() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    const pageSize = 200;
    final rows = <Map<String, dynamic>>[];
    var from = 0;
    while (true) {
      final page = await _client.from('notifications')
          .select('id,title,body,category,related_entity_type,related_entity_id,read_at,created_at')
          .eq('recipient_uid', uid)
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(from, from + pageSize - 1);
      rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
      if (page.length < pageSize) break;
      from += pageSize;
    }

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
    await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_uid', uid)
        .eq('is_active', true)
        .eq('id', id);
  }

  Future<void> markAllRead(List<String> ids) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    if (ids.isEmpty) return;
    await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_uid', uid)
        .eq('is_active', true)
        .inFilter('id', ids);
  }
}
