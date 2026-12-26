import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/crm_activity.dart';

abstract interface class CrmRepository {
  Future<List<CrmActivity>> getActivities({String? clientId});
  Future<List<CrmActivity>> getRecentActivities({int limit = 4});
  Future<Map<String, int>> getDashboardSummary();
  Future<void> saveActivity(CrmActivity activity);
  Future<void> deleteActivity(String id);
}

class SupabaseCrmRepository implements CrmRepository {
  SupabaseCrmRepository(this._client);
  final SupabaseClient _client;

  static const int _pageSize = 500;

  Future<List<Map<String, dynamic>>> _fetchActivityRows({
    required String table,
    required String columns,
    String? clientId,
    int? limit,
  }) async {
    final output = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      var query = _client.from(table).select(columns);
      if (clientId != null) query = query.eq('client_id', clientId);
      final response = limit == null
          ? await query
              .order('occurred_at', ascending: false)
              .order('id', ascending: false)
              .range(offset, offset + _pageSize - 1)
          : await query
              .order('occurred_at', ascending: false)
              .order('id', ascending: false)
              .limit(limit);
      final page = response
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
      output.addAll(page);
      if (limit != null || page.length < _pageSize) break;
      offset += page.length;
    }
    return output;
  }

  @override
  Future<List<CrmActivity>> getRecentActivities({int limit = 4}) async {
    final boundedLimit = limit.clamp(1, 20);
    final timelineResults = await Future.wait<List<Map<String, dynamic>>>([
      _fetchActivityRows(
        table: 'client_activities',
        columns: 'id,client_id,activity_type,title,description,outcome,follow_up_status,priority,occurred_at,follow_up_at,performed_by_uid',
        limit: boundedLimit,
      ),
      _fetchActivityRows(
        table: 'sales_activities',
        columns: 'id,client_id,activity_type,title,description,outcome,follow_up_status,occurred_at,follow_up_at,performed_by_uid',
        limit: boundedLimit,
      ).catchError((_) => <Map<String, dynamic>>[]),
    ]);
    return _mapActivityRows(timelineResults[0], timelineResults[1]);
  }

  @override
  Future<Map<String, int>> getDashboardSummary() async {
    Future<int> countRows(String table) async {
      final response = await _client.from(table).count(CountOption.exact);
      return response.count;
    }

    Future<int> countPendingFollowUps(String table) async {
      final rows = await _client.from(table)
          .select('id')
          .eq('follow_up_status', 'pending')
          .or('activity_type.eq.follow_up,follow_up_at.not.is.null');
      return rows.length;
    }

    final results = await Future.wait([
      countRows('client_activities'),
      countRows('sales_activities').catchError((_) => 0),
      countPendingFollowUps('client_activities'),
      countPendingFollowUps('sales_activities').catchError((_) => 0),
    ]);
    return {
      'activities': results[0] + results[1],
      'pendingFollowUps': results[2] + results[3],
    };
  }

  List<CrmActivity> _mapActivityRows(
    List<Map<String, dynamic>> crmRows,
    List<Map<String, dynamic>> salesRows,
  ) {
    return _mapActivityRows(crmRows, salesRows);
  }

  @override
  Future<void> saveActivity(CrmActivity activity) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AuthException('يجب تسجيل الدخول أولاً.');
    final values = <String, dynamic>{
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
        'client_id': activity.clientId,
        ...values,
        'performed_by_uid': uid,
      });
    } else {
      final updated = await _client.from('client_activities').update(values)
          .eq('id', activity.id).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('لم يتم تحديث النشاط؛ ربما لم يعد موجودًا أو لا تملك الصلاحية.');
      }
    }
  }

  @override
  Future<void> deleteActivity(String id) async {
    final deleted = await _client.from('client_activities').delete()
        .eq('id', id).select('id').maybeSingle();
    if (deleted == null) {
      throw StateError('لم يتم حذف النشاط؛ ربما لم يعد موجودًا أو لا تملك الصلاحية.');
    }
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
  Future<List<CrmActivity>> getRecentActivities({int limit = 4}) async =>
      (await getActivities()).take(limit.clamp(1, 20)).toList(growable: false);
  @override
  Future<Map<String, int>> getDashboardSummary() async => {
    'activities': _items.length,
    'pendingFollowUps': _items.where((a) => a.isFollowUp && a.status == CrmFollowUpStatus.pending).length,
  };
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
  'follow_up' => CrmActivityType.followUp,
  'status_change' => CrmActivityType.note,
  _ => CrmActivityType.note,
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
