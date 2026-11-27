import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/providers/core_providers.dart';
import '../data/crm_repository.dart';
import '../data/demo_crm_repository.dart';
import '../domain/crm_activity.dart';

final crmRepositoryProvider = Provider<CrmRepository>((ref) {
  if (AppConfig.useDemoData) return DemoCrmRepository();
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase غير مهيأ. لا يمكن حفظ سجل CRM محليًا.');
  return SupabaseCrmRepository(client);
});
final crmActivitiesProvider = FutureProvider<List<CrmActivity>>(
  (ref) => ref.watch(crmRepositoryProvider).getActivities(),
);
final crmActionsProvider = Provider<CrmActions>((ref) => CrmActions(ref));

class CrmActions {
  CrmActions(this.ref);
  final Ref ref;

  Future<void> save(CrmActivity activity) async {
    await ref.read(crmRepositoryProvider).saveActivity(activity);
    ref.invalidate(crmActivitiesProvider);
  }

  Future<void> delete(String id) async {
    await ref.read(crmRepositoryProvider).deleteActivity(id);
    ref.invalidate(crmActivitiesProvider);
  }
}
