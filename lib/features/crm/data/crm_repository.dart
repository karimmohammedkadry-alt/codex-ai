import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/crm_activity.dart';

abstract interface class CrmRepository {
  Future<List<CrmActivity>> getActivities({String? clientId});
  Future<void> saveActivity(CrmActivity activity);
  Future<void> deleteActivity(String id);
}

/// Persists the customer timeline in Supabase; RLS controls visible clients.
class SupabaseCrmRepository implements CrmRepository {
  SupabaseCrmRepository(this._client);
  final SupabaseClient _client;

  static const _selection =
      'id,client_id,performed_by_uid,activity_type,title,description,outcome,follow_up_status,priority,occurred_at,follow_up_at,clients!client_activities_client_id_fkey(full_name)';

  @override
  Future<List<CrmActivity>> getActivities({String? clientId}) async {
    var query = _client.from('client_activities').select(_selection);
    if (clientId != null) query = query.eq('client_id', clientId);
    final rows = await query.order('occurred_at', ascending: false);
    return rows.map((row) => _fromMap(row)).toList(growable: false);
  }

  @override
  Future<void> saveActivity(CrmActivity activity) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('يجب تسجيل الدخول قبل حفظ نشاط CRM.');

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

    if (activity.performedByUid == null) {
      await _client.from('client_activities').insert({
        'id': activity.id,
        ...values,
        'performed_by_uid': uid,
      });
      return;
    }

    final updated = await _client
        .from('client_activities')
        .update(values)
        .eq('id', activity.id)
        .select('id');
    if (updated.isEmpty) {
      throw StateError('لم يتم تحديث نشاط CRM. تحقق من صلاحياتك ومن ارتباط العميل بك.');
    }
  }

  @override
  Future<void> deleteActivity(String id) async {
    final deleted = await _client
        .from('client_activities')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) {
      throw StateError('لم يتم حذف النشاط. قد لا تملك صلاحية الحذف.');
    }
  }

  CrmActivity _fromMap(Map<String, dynamic> row) {
    final relatedClient = row['clients'];
    final clientName = relatedClient is Map
        ? relatedClient['full_name']?.toString() ?? ''
        : '';
    final rawFollowUp = row['follow_up_at'];
    return CrmActivity(
      id: row['id'] as String,
      clientId: row['client_id'] as String,
      clientName: clientName,
      title: row['title'] as String? ?? '',
      description: row['description'] as String? ?? '',
      type: CrmActivityType.values.firstWhere(
        (value) => value.databaseValue == row['activity_type'],
        orElse: () => CrmActivityType.note,
      ),
      createdAt: DateTime.parse(row['occurred_at'] as String).toLocal(),
      followUpAt: rawFollowUp == null
          ? null
          : DateTime.parse(rawFollowUp as String).toLocal(),
      status: CrmFollowUpStatus.values.firstWhere(
        (value) => value.databaseValue == row['follow_up_status'],
        orElse: () => CrmFollowUpStatus.pending,
      ),
      priority: CrmPriority.values.firstWhere(
        (value) => value.databaseValue == row['priority'],
        orElse: () => CrmPriority.medium,
      ),
      performedByUid: row['performed_by_uid'] as String?,
      outcome: row['outcome'] as String?,
    );
  }

  String? _nullable(String value) => value.trim().isEmpty ? null : value.trim();
}
