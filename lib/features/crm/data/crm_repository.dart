import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/crm_activity.dart';

abstract interface class CrmRepository {
  Future<List<CrmActivity>> getActivities({String? clientId, bool includeSalesActivities = true});
  Future<List<CrmActivity>> getRecentActivities({int limit = 4, bool includeSalesActivities = true});
  Future<Map<String, int>> getDashboardSummary({bool includeSalesActivities = true});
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
  Future<List<CrmActivity>> getActivities({
    String? clientId,
    bool includeSalesActivities = true,
  }) async {
    final clientRows = await _fetchActivityRows(
      table: 'client_activities',
      columns: 'id,client_id,activity_type,title,description,outcome,follow_up_status,priority,occurred_at,follow_up_at,performed_by_uid',
      clientId: clientId,
    );
    if (!includeSalesActivities) {
      return _mapActivityRows(clientRows, const <Map<String, dynamic>>[]);
    }
    final salesRows = await _fetchActivityRows(
      table: 'sales_activities',
      columns: 'id,client_id,activity_type,title,description,outcome,follow_up_status,occurred_at,follow_up_at,performed_by_uid',
      clientId: clientId,
    );
    return _mapActivityRows(clientRows, salesRows);
  }

  @override
  Future<List<CrmActivity>> getRecentActivities({
    int limit = 4,
    bool includeSalesActivities = true,
  }) async {
    final boundedLimit = limit.clamp(1, 20).toInt();
    final clientRows = await _fetchActivityRows(
      table: 'client_activities',
      columns: 'id,client_id,activity_type,title,description,outcome,follow_up_status,priority,occurred_at,follow_up_at,performed_by_uid',
      limit: boundedLimit,
    );
    if (!includeSalesActivities) {
      final activities = await _mapActivityRows(
        clientRows,
        const <Map<String, dynamic>>[],
      );
      return activities.take(boundedLimit).toList(growable: false);
    }
    final salesRows = await _fetchActivityRows(
      table: 'sales_activities',
      columns: 'id,client_id,activity_type,title,description,outcome,follow_up_status,occurred_at,follow_up_at,performed_by_uid',
      limit: boundedLimit,
    );
    final activities = await _mapActivityRows(clientRows, salesRows);
    return activities.take(boundedLimit).toList(growable: false);
  }

  @override
  Future<Map<String, int>> getDashboardSummary({
    bool includeSalesActivities = true,
  }) async {
    Future<int> countRows(String table) async =>
        await _client.from(table).count(CountOption.exact);

    Future<int> countPendingFollowUps(String table) async =>
        await _client.from(table)
            .count(CountOption.exact)
            .eq('follow_up_status', 'pending')
            .or('activity_type.eq.follow_up,follow_up_at.not.is.null');

    final clientResults = await Future.wait([
      countRows('client_activities'),
      countPendingFollowUps('client_activities'),
    ]);
    var activityCount = clientResults[0];
    var pendingFollowUps = clientResults[1];
    if (includeSalesActivities) {
      final salesResults = await Future.wait([
        countRows('sales_activities'),
        countPendingFollowUps('sales_activities'),
      ]);
      activityCount += salesResults[0];
      pendingFollowUps += salesResults[1];
    }
    return {
      'activities': activityCount,
      'pendingFollowUps': pendingFollowUps,
    };
  }

  Future<List<CrmActivity>> _mapActivityRows(
    List<Map<String, dynamic>> crmRows,
    List<Map<String, dynamic>> salesRows,
  ) async {
    final clientIds = <String>{
      ...crmRows.map((r) => r['client_id'] as String),
      ...salesRows.map((r) => r['client_id'] as String),
    }.toList();
    final names = <String, String>{};
    final phones = <String, String>{};
    final emails = <String, String>{};
    if (clientIds.isNotEmpty) {
      try {
        final clients = await _client.from('clients')
            .select('id,full_name,phone,email')
            .inFilter('id', clientIds);
        for (final row in clients) {
          final id = row['id'] as String;
          names[id] = row['full_name'] as String? ?? '';
          phones[id] = row['phone'] as String? ?? '';
          emails[id] = row['email'] as String? ?? '';
        }
      } catch (_) {
        // Timeline rows remain useful when optional client labels are hidden.
      }
    }
    final activities = <CrmActivity>[
      ...crmRows.map((row) => CrmActivity(
        id: row['id'] as String,
        clientId: row['client_id'] as String,
        clientName: names[row['client_id']] ?? '',
        clientPhone: phones[row['client_id']] ?? '',
        clientEmail: emails[row['client_id']] ?? '',
        title: row['title'] as String? ?? '',
        description: row['description'] as String? ?? '',
        outcome: row['outcome'] as String?,
        type: _activityType(row['activity_type'] as String?),
        createdAt: DateTime.tryParse(row['occurred_at'] as String? ?? '') ?? DateTime.now(),
        followUpAt: DateTime.tryParse(row['follow_up_at'] as String? ?? ''),
        status: _followUpStatus(row['follow_up_status'] as String?),
        priority: _crmPriority(row['priority'] as String?),
        performedByUid: row['performed_by_uid'] as String?,
      )),
      ...salesRows.map((row) => CrmActivity(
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
        priority: CrmPriority.medium,
        performedByUid: row['performed_by_uid'] as String?,
        isSalesActivity: true,
      )),
    ];
    activities.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return activities;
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
  Future<List<CrmActivity>> getActivities({String? clientId, bool includeSalesActivities = true}) async {
    final values = _items.where((e) => clientId == null || e.clientId == clientId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(values);
  }
  @override
  Future<List<CrmActivity>> getRecentActivities({int limit = 4, bool includeSalesActivities = true}) async =>
      (await getActivities()).take(limit.clamp(1, 20).toInt()).toList(growable: false);
  @override
  Future<Map<String, int>> getDashboardSummary({bool includeSalesActivities = true}) async => {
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
