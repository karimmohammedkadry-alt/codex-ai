import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../data/crm_repository.dart';
import '../domain/crm_activity.dart';

final crmRepositoryProvider = Provider<CrmRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured; demo data is disabled.');
  return SupabaseCrmRepository(client);
});
final crmActivitiesProvider = FutureProvider<List<CrmActivity>>((ref) async {
  try {
    return await ref.watch(crmRepositoryProvider).getActivities();
  } catch (error, stackTrace) {
    AppLogger.error('CRM activity loading failed', error, stackTrace);
    rethrow;
  }
});
final crmActionsProvider = Provider<CrmActions>((ref) => CrmActions(ref));

class CrmActions {
  CrmActions(this.ref);
  final Ref ref;
  Future<void> save(CrmActivity activity) async {
    try {
      await ref.read(crmRepositoryProvider).saveActivity(activity);
      ref.invalidate(crmActivitiesProvider);
    } catch (error, stackTrace) {
      AppLogger.error('CRM activity save failed', error, stackTrace);
      rethrow;
    }
  }
  Future<void> delete(String id) async {
    try {
      await ref.read(crmRepositoryProvider).deleteActivity(id);
      ref.invalidate(crmActivitiesProvider);
    } catch (error, stackTrace) {
      AppLogger.error('CRM activity deletion failed', error, stackTrace);
      rethrow;
    }
  }
}
