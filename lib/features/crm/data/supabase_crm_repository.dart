import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/crm_activity.dart';
import 'crm_repository.dart';

class SupabaseCrmRepository implements CrmRepository {
  SupabaseCrmRepository(this._client);
  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw StateError('يجب تسجيل الدخول أولاً.');
    return id;
  }

  @override
  Future<List<CrmActivity>> getActivities({String? clientId}) async {
    var query = _client.from('client_activities').select();
    if (clientId != null && clientId.isNotEmpty) query = query.eq('client_id', clientId);
    final rows = await query.order('occurred_at', ascending: false);
    final clientIds = rows.map((r) => r['client_id'] as String).toSet().toList();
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
  Future<void> saveActivity(CrmActivity activity) async {
    final existing = await _client.from('client_activities').select('id').eq('id', activity.id).maybeSingle();
    final values = <String, dynamic>{
      'client_id': activity.clientId,
      'activity_type': activity.type.databaseValue,
      'title': activity.title.trim(),
      'description': _nullable(activity.description),
      'outcome': _nullable(activity.outcome ?? ''),
      'follow_up_status': activity.status.databaseValue,
      'priority': activity.priority.databaseValue,
      'occurred_at': activity.createdAt.toUtc().toIso8601String(),
      'follow_up_at': activity.followUpAt?.toUtc().toIso8601String(),
    };
    if (existing == null) {
      values['id'] = activity.id;
      values['performed_by_uid'] = _uid;
      await _client.from('client_activities').insert(values);
    } else {
      await _client.from('client_activities').update(values).eq('id', activity.id);
    }
  }

  @override
  Future<void> deleteActivity(String id) async {
    await _client.from('client_activities').delete().eq('id', id);
  }

  CrmActivity _fromRow(Map<String, dynamic> row, String clientName) => CrmActivity(
    id: row['id'] as String,
    clientId: row['client_id'] as String,
    clientName: clientName,
    title: row['title'] as String? ?? '',
    description: row['description'] as String? ?? '',
    type: _type(row['activity_type'] as String?),
    createdAt: DateTime.tryParse(row['occurred_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
    followUpAt: DateTime.tryParse(row['follow_up_at'] as String? ?? '')?.toLocal(),
    status: _followUpStatus(row['follow_up_status'] as String?),
    priority: _priority(row['priority'] as String?),
    performedByUid: row['performed_by_uid'] as String?,
    outcome: row['outcome'] as String?,
  );

  CrmActivityType _type(String? value) => switch (value) {
    'call' => CrmActivityType.call,
    'whatsapp' => CrmActivityType.whatsapp,
    'email' => CrmActivityType.email,
    'meeting' => CrmActivityType.meeting,
    'follow_up' => CrmActivityType.followUp,
    _ => CrmActivityType.note,
  };
  CrmFollowUpStatus _followUpStatus(String? value) => switch (value) {
    'completed' => CrmFollowUpStatus.completed,
    'cancelled' => CrmFollowUpStatus.cancelled,
    _ => CrmFollowUpStatus.pending,
  };
  CrmPriority _priority(String? value) => switch (value) {
    'low' => CrmPriority.low,
    'high' => CrmPriority.high,
    _ => CrmPriority.medium,
  };
  String? _nullable(String value) => value.trim().isEmpty ? null : value.trim();
}
