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
  });
  final String id;
  final String title;
  final String body;
  final String category;
  final String? relatedEntityId;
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

    for (final task in tasks.where((t) =>
        t.status != TaskStatus.done && t.status != TaskStatus.cancelled)) {
      final overdue = task.dueAt.isBefore(now);
      final dueSoon = !overdue && task.dueAt.difference(now).inHours <= 24;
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

    if (notices.isNotEmpty) {
      await _client.from('notifications').upsert(
        notices,
        onConflict: 'recipient_uid,category,related_entity_id',
        ignoreDuplicates: true,
      );
    }

    return fetchNotifications();
  }

  Future<List<CodexNotification>> fetchNotifications() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    final rows = await _client.from('notifications')
        .select('id,title,body,category,related_entity_id,read_at,created_at')
        .order('created_at', ascending: false)
        .limit(200);

    return rows
        .map((row) => CodexNotification(
          id: row['id'] as String,
          title: row['title'] as String? ?? '',
          body: row['body'] as String? ?? '',
          category: row['category'] as String? ?? 'general',
          relatedEntityId: row['related_entity_id'] as String?,
          createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ?? DateTime.now(),
          readAt: DateTime.tryParse(row['read_at'] as String? ?? ''),
        ))
        .toList();
  }

  Future<void> markRead(String id) async {
    await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id);
  }

  Future<void> markAllRead(List<String> ids) async {
    if (ids.isEmpty) return;
    await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .inFilter('id', ids);
  }
}
