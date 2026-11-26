import '../domain/crm_activity.dart';

abstract interface class CrmRepository {
  Future<List<CrmActivity>> getActivities({String? clientId});
  Future<void> saveActivity(CrmActivity activity);
  Future<void> deleteActivity(String id);
}

/// Phase 37 intentionally uses in-memory data only. persistent backend integration is deferred to Phase 41.
class DemoCrmRepository implements CrmRepository {
  // Intentionally empty: CRM activities are created from real user actions.
  final List<CrmActivity> _items = [];
  @override
  Future<List<CrmActivity>> getActivities({String? clientId}) async {
    final values = _items.where((e) => clientId == null || e.clientId == clientId).toList()..sort((a,b) => b.createdAt.compareTo(a.createdAt));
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
