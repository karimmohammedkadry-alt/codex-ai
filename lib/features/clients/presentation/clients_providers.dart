import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/clients_repository.dart';
import '../domain/client.dart';

final clientsRepositoryProvider = Provider<ClientsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured; demo data is disabled.');
  return SupabaseClientsRepository(client);
});
final clientsShowArchivedProvider = StateProvider<bool>((ref) => false);

final clientsProvider = FutureProvider<List<Client>>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  final canViewClients = policy?.allows(CodexPermission.viewClients) == true;
  final showArchived = ref.watch(clientsShowArchivedProvider);
  if (!canViewClients ||
      (showArchived && policy?.allows(CodexPermission.viewAllClients) != true)) {
    return const <Client>[];
  }

  try {
    return await ref.watch(clientsRepositoryProvider).getClients(
      includeArchived: showArchived,
    );
  } catch (error, stackTrace) {
    AppLogger.error('Clients list loading failed', error, stackTrace);
    rethrow;
  }
});
final clientByIdProvider = FutureProvider.family<Client?, String>((ref, clientId) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (policy?.allows(CodexPermission.viewClients) != true) return null;
  try {
    return await ref.watch(clientsRepositoryProvider).getClientById(clientId);
  } catch (error, stackTrace) {
    AppLogger.error('Client detail loading failed', error, stackTrace);
    rethrow;
  }
});

final clientsDashboardCountProvider = FutureProvider<int>((ref) async {
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (policy?.allows(CodexPermission.viewClients) != true) return 0;
  return ref.watch(clientsRepositoryProvider).getActiveClientCount();
});

final clientsActionsProvider = Provider<ClientsActions>((ref) => ClientsActions(ref));

final clientAssigneeNamesProvider = FutureProvider<Map<String, String>>((ref) async {
  final db = ref.watch(supabaseClientProvider);
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (db == null || policy == null ||
      (!policy.allows(CodexPermission.viewChat) &&
       !policy.allows(CodexPermission.assignClients))) {
    return const {};
  }
  try {
    final rows = <Map<String, dynamic>>[];
    const pageSize = 500;
    var offset = 0;
    while (true) {
      final page = await db.from('chat_contacts')
          .select('firebase_uid,full_name,username')
          .order('firebase_uid')
          .range(offset, offset + pageSize - 1);
      rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
      if (page.length < pageSize) break;
      offset += page.length;
    }
    return {
      for (final row in rows)
        row['firebase_uid'] as String:
            ((row['full_name'] as String?)?.trim().isNotEmpty == true
                ? (row['full_name'] as String).trim()
                : (row['username'] as String? ?? 'موظف')),
    };
  } catch (_) {
    return const {};
  }
});

class ClientsActions {
  ClientsActions(this.ref);
  final Ref ref;
  Future<void> save(Client client) async {
    try {
      await ref.read(clientsRepositoryProvider).saveClient(client);
      ref.invalidate(clientsProvider);
      ref.invalidate(clientByIdProvider(client.id));
      ref.invalidate(clientsDashboardCountProvider);
    } catch (error, stackTrace) {
      AppLogger.error('Client save failed', error, stackTrace);
      rethrow;
    }
  }
  Future<void> archive(String id) async {
    try {
      await ref.read(clientsRepositoryProvider).archiveClient(id);
      ref.invalidate(clientsProvider);
      ref.invalidate(clientByIdProvider(id));
      ref.invalidate(clientsDashboardCountProvider);
    } catch (error, stackTrace) {
      AppLogger.error('Client archive failed', error, stackTrace);
      rethrow;
    }
  }

  Future<void> restore(String id) async {
    try {
      await ref.read(clientsRepositoryProvider).restoreClient(id);
      ref.invalidate(clientsProvider);
      ref.invalidate(clientByIdProvider(id));
      ref.invalidate(clientsDashboardCountProvider);
    } catch (error, stackTrace) {
      AppLogger.error('Client restore failed', error, stackTrace);
      rethrow;
    }
  }
}
