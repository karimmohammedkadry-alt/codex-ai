import 'package:supabase_flutter/supabase_flutter.dart';

class CodexNotification {
  const CodexNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.createdAt,
    this.relatedEntityType,
    this.relatedEntityId,
    this.readAt,
  });
  final String id;
  final String title;
  final String body;
  final String category;
  final DateTime createdAt;
  final String? relatedEntityType;
  final String? relatedEntityId;
  final DateTime? readAt;
  bool get isRead => readAt != null;
}

abstract interface class NotificationsRepository {
  Future<List<CodexNotification>> getNotifications();
  Future<void> markRead(String id);
  Future<void> markAllRead();
}

class SupabaseNotificationsRepository implements NotificationsRepository {
  SupabaseNotificationsRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<CodexNotification>> getNotifications() async {
    final rows = await _client.from('notifications')
        .select('id,title,body,category,related_entity_type,related_entity_id,read_at,created_at')
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((row) => CodexNotification(
      id: row['id'] as String,
      title: row['title'] as String? ?? '',
      body: row['body'] as String? ?? '',
      category: row['category'] as String? ?? 'general',
      relatedEntityType: row['related_entity_type'] as String?,
      relatedEntityId: row['related_entity_id'] as String?,
      readAt: row['read_at'] == null ? null : DateTime.parse(row['read_at'] as String).toLocal(),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    )).toList(growable: false);
  }

  @override
  Future<void> markRead(String id) async {
    final rows = await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id).isFilter('read_at', null).select('id');
    if (rows.isEmpty) {
      final existing = await _client.from('notifications').select('id,read_at').eq('id', id).maybeSingle();
      if (existing == null) throw StateError('الإشعار غير موجود أو لا تملك صلاحية الوصول إليه.');
    }
  }

  @override
  Future<void> markAllRead() async {
    await _client.from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .isFilter('read_at', null);
  }
}
