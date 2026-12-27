import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/crm_repository.dart';
import '../domain/crm_activity.dart';

final crmRepositoryProvider = Provider<CrmRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured; demo data is disabled.');
  return SupabaseCrmRepository(client);
});
final crmActivitiesProvider = FutureProvider<List<CrmActivity>>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final canViewCrm = policy?.allows(CodexPermission.viewCrm) == true;
  if (!canViewCrm) return const <CrmActivity>[];
  final canViewSales = policy?.allows(CodexPermission.viewSales) == true;

  try {
    return await ref.watch(crmRepositoryProvider).getActivities(includeSalesActivities: canViewSales);
  } catch (error, stackTrace) {
    AppLogger.error('CRM activity loading failed', error, stackTrace);
    rethrow;
  }
});
final crmDashboardSummaryProvider = FutureProvider<Map<String, int>>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (policy?.allows(CodexPermission.viewCrm) != true) {
    return const {'activities': 0, 'pendingFollowUps': 0};
  }
  final canViewSales = policy?.allows(CodexPermission.viewSales) == true;
  return ref.watch(crmRepositoryProvider).getDashboardSummary(
    includeSalesActivities: canViewSales,
  );
});

final crmDashboardRecentActivitiesProvider = FutureProvider<List<CrmActivity>>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (policy?.allows(CodexPermission.viewCrm) != true) {
    return const <CrmActivity>[];
  }
  final canViewSales = policy?.allows(CodexPermission.viewSales) == true;
  return ref.watch(crmRepositoryProvider).getRecentActivities(
    limit: 4,
    includeSalesActivities: canViewSales,
  );
});

final crmActionsProvider = Provider<CrmActions>((ref) => CrmActions(ref));

class CrmActions {
  CrmActions(this.ref);
  final Ref ref;
  Future<void> save(CrmActivity activity) async {
    try {
      await ref.read(crmRepositoryProvider).saveActivity(activity);
      ref.invalidate(crmActivitiesProvider);
      ref.invalidate(crmDashboardSummaryProvider);
      ref.invalidate(crmDashboardRecentActivitiesProvider);
    } catch (error, stackTrace) {
      AppLogger.error('CRM activity save failed', error, stackTrace);
      rethrow;
    }
  }
  Future<void> delete(String id) async {
    try {
      await ref.read(crmRepositoryProvider).deleteActivity(id);
      ref.invalidate(crmActivitiesProvider);
      ref.invalidate(crmDashboardSummaryProvider);
      ref.invalidate(crmDashboardRecentActivitiesProvider);
    } catch (error, stackTrace) {
      AppLogger.error('CRM activity deletion failed', error, stackTrace);
      rethrow;
    }
  }
}
