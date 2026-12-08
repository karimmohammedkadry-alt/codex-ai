import '../domain/crm_activity.dart';

/// Contract for the persistent CRM activity data source.
/// No in-memory or sample-data implementation is provided.
abstract interface class CrmRepository {
  Future<List<CrmActivity>> getActivities({String? clientId});
  Future<void> saveActivity(CrmActivity activity);
  Future<void> deleteActivity(String id);
}
