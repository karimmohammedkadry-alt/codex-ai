import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/crm_repository.dart';
import '../domain/crm_activity.dart';

/// Fails closed until the persistent Supabase repository is implemented.
final crmRepositoryProvider = Provider<CrmRepository>((ref) {
  throw StateError('مصدر بيانات أنشطة CRM الدائم غير متصل بعد.');
});
final crmActivitiesProvider = FutureProvider<List<CrmActivity>>((ref) => ref.watch(crmRepositoryProvider).getActivities());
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
