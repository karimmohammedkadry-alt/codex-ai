import 'dart:async';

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
final crmActivitiesProvider =
    AsyncNotifierProvider<CrmActivitiesNotifier, List<CrmActivity>>(
  CrmActivitiesNotifier.new,
);

class CrmActivitiesNotifier extends AsyncNotifier<List<CrmActivity>> {
  bool _refreshRequested = false;
  bool _refreshing = false;

  @override
  Future<List<CrmActivity>> build() async {
    ref.watch(accessPolicyProvider);
    ref.watch(crmRepositoryProvider);
    var activities = await _loadCrmActivities(ref);
    // Do not lose an activity saved while the first list query was in flight.
    if (_refreshRequested) {
      _refreshRequested = false;
      try {
        activities = await _loadCrmActivities(ref);
      } catch (error, stackTrace) {
        AppLogger.warning('Post-write CRM reconciliation failed; keeping first successful load', error, stackTrace);
      }
    }
    return activities;
  }

  Future<void> refreshQuietly() async {
    if (ref.read(accessPolicyProvider).valueOrNull == null) return;
    if (state.isLoading || _refreshing) {
      _refreshRequested = true;
      return;
    }
    _refreshing = true;
    final previous = state.valueOrNull;
    try {
      state = AsyncData(await _loadCrmActivities(ref));
    } catch (error, stackTrace) {
      if (previous == null) state = AsyncError(error, stackTrace);
      AppLogger.warning('Quiet CRM refresh deferred; keeping current activity list', error, stackTrace);
    } finally {
      _refreshing = false;
      if (_refreshRequested && !state.isLoading) {
        _refreshRequested = false;
        unawaited(refreshQuietly());
      }
    }
  }

  void upsertLocal(CrmActivity activity) {
    final current = state.valueOrNull;
    if (current == null) return;
    final next = List<CrmActivity>.of(current);
    final index = next.indexWhere((item) => item.id == activity.id);
    if (index < 0) {
      next.insert(0, activity);
    } else {
      next[index] = activity;
    }
    next.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    state = AsyncData(next);
  }

  void removeLocal(String id) {
    final current = state.valueOrNull;
    if (current == null) return;
    state = AsyncData(current.where((item) => item.id != id).toList(growable: false));
  }
}

Future<List<CrmActivity>> _loadCrmActivities(Ref ref) async {
  final policy = ref.read(accessPolicyProvider).valueOrNull;
  final canViewCrm = policy?.allows(CodexPermission.viewCrm) == true;
  if (policy == null || !canViewCrm) return const <CrmActivity>[];
  try {
    return await ref.read(crmRepositoryProvider).getActivities();
  } catch (error, stackTrace) {
    AppLogger.error('CRM activity loading failed', error, stackTrace);
    rethrow;
  }
}
final crmActionsProvider = Provider<CrmActions>((ref) => CrmActions(ref));

class CrmActions {
  CrmActions(this.ref);
  final Ref ref;
  Future<void> save(CrmActivity activity) async {
    try {
      await ref.read(crmRepositoryProvider).saveActivity(activity);
      ref.read(crmActivitiesProvider.notifier).upsertLocal(activity);
      unawaited(ref.read(crmActivitiesProvider.notifier).refreshQuietly());
    } catch (error, stackTrace) {
      AppLogger.error('CRM activity save failed', error, stackTrace);
      rethrow;
    }
  }
  Future<void> delete(String id) async {
    try {
      await ref.read(crmRepositoryProvider).deleteActivity(id);
      ref.read(crmActivitiesProvider.notifier).removeLocal(id);
    } catch (error, stackTrace) {
      AppLogger.error('CRM activity deletion failed', error, stackTrace);
      rethrow;
    }
  }
}
