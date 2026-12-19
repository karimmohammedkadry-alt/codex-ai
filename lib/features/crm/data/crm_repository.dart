import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/crm_activity.dart';

abstract interface class CrmRepository {
  Future<List<CrmActivity>> getActivities({String? clientId});
  Future<void> saveActivity(CrmActivity activity);
  Future<void> deleteActivity(String id);
}

class SupabaseCrmRepository implements CrmRepository {
  SupabaseCrmRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<List<CrmActivity>> getActivities({String? clientId}) async {
    final columns = 'id,client_id,activity_type,title,description,outcome,follow_up_status,priority,occurred_at,follow_up_at,performed_by_uid';
    final rows = clientId == null
        ? await _client.from('client_activities').select(columns).order('occurred_at', ascending: false)
        : await _client.from('client_activities').select(columns).eq('client_id', clientId).order('occurred_at', ascending: false);
    final clientIds = rows.map((r) => r['client_id'] as String).toSet().toList();
    final names = <String, String>{};
    final phones = <String, String>{};
    if (clientIds.isNotEmpty) {
      final clients = await _client.from('clients').select('id,full_name,phone').inFilter('id', clientIds);
      for (final row in clients) {
        final id = row['id'] as String;
        names[id] = row['full_name'] as String? ?? '';
        phones[id] = row['phone'] as String? ?? '';
      }
    }
    return rows.map((row) => CrmActivity(
      id: row['id'] as String,
      clientId: row['client_id'] as String,
      clientName: names[row['client_id']] ?? '',
      clientPhone: phones[row['client_id']] ?? '',
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      outcome: row['outcome'] as String?,
      type: _activityType(row['activity_type'] as String?),
      createdAt: DateTime.tryParse(row['occurred_at'] as String? ?? '') ?? DateTime.now(),
      followUpAt: DateTime.tryParse(row['follow_up_at'] as String? ?? ''),
      status: _followUpStatus(row['follow_up_status'] as String?),
      priority: _crmPriority(row['priority'] as String?),
      performedByUid: row['performed_by_uid'] as String?,
    )).toList();
  }

  @override
  Future<void> saveActivity(CrmActivity activity) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    final values = <String, dynamic>{
      'client_id': activity.clientId,
      'activity_type': activity.type.databaseValue,
      'title': activity.title.trim(),
      'description': activity.description.trim().isEmpty ? null : activity.description.trim(),
      'outcome': activity.outcome,
      'follow_up_status': activity.status.databaseValue,
      'priority': activity.priority.databaseValue,
      'occurred_at': activity.createdAt.toUtc().toIso8601String(),
      'follow_up_at': activity.followUpAt?.toUtc().toIso8601String(),
    };
    if (activity.performedByUid == null) {
      await _client.from('client_activities').insert({
        'id': activity.id,
        ...values,
        'performed_by_uid': uid,
      });
    } else {
      await _client.from('client_activities').update(values).eq('id', activity.id);
    }
  }

  @override
  Future<void> deleteActivity(String id) async {
    await _client.from('client_activities').delete().eq('id', id);
  }
}

class DemoCrmRepository implements CrmRepository {
  final List<CrmActivity> _items = [];
  @override
  Future<List<CrmActivity>> getActivities({String? clientId}) async {
    final values = _items.where((e) => clientId == null || e.clientId == clientId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(values);
  }
  @override
  Future<void> saveActivity(CrmActivity activity) async {
    final index = _items.indexWhere((e) => e.id == activity.id);
    if (index == -1) { _items.add(activity); } else { _items[index] = activity; }
  }
  @override
  Future<void> deleteActivity(String id) async => _items.removeWhere((e) => e.id == id);
}

CrmActivityType _activityType(String? value) => switch (value) {
  'call' => CrmActivityType.call,
  'whatsapp' => CrmActivityType.whatsapp,
  'email' => CrmActivityType.email,
  'meeting' => CrmActivityType.meeting,
  'note' => CrmActivityType.note,
  _ => CrmActivityType.followUp,
};
CrmFollowUpStatus _followUpStatus(String? value) => switch (value) {
  'completed' => CrmFollowUpStatus.completed,
  'cancelled' => CrmFollowUpStatus.cancelled,
  _ => CrmFollowUpStatus.pending,
};
CrmPriority _crmPriority(String? value) => switch (value) {
  'low' => CrmPriority.low,
  'high' => CrmPriority.high,
  _ => CrmPriority.medium,
};
