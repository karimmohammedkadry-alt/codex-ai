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

final clientAssignableEmployeesProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final db = ref.watch(supabaseClientProvider);
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (db == null || policy?.allows(CodexPermission.assignClients) != true) {
    return const <Map<String, dynamic>>[];
  }

  final rows = await db.from('chat_contacts')
      .select('firebase_uid,full_name,username,role,job_title,department')
      .order('full_name');
  return rows.map((row) => Map<String, dynamic>.from(row)).toList();
});

final clientsActionsProvider = Provider<ClientsActions>((ref) => ClientsActions(ref));

final clientAssignmentHistoryProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((ref, clientId) async {
  final db = ref.watch(supabaseClientProvider);
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (db == null || policy == null ||
      !policy.allows(CodexPermission.viewClients)) {
    return const <Map<String, dynamic>>[];
  }

  const pageSize = 200;
  final history = <Map<String, dynamic>>[];
  var offset = 0;
  while (true) {
    final page = await db.from('client_assignments')
        .select('id,employee_uid,assigned_by_uid,assigned_at,unassigned_at,assignment_note')
        .eq('client_id', clientId)
        .order('assigned_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + pageSize - 1);
    history.addAll(page.map((row) => Map<String, dynamic>.from(row)));
    if (page.length < pageSize) break;
    offset += page.length;
  }
  return history;
});

final clientsAssigneeNamesProvider = FutureProvider<Map<String, String>>((ref) async {
  final db = ref.watch(supabaseClientProvider);
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (db == null || policy == null ||
      (!policy.allows(CodexPermission.viewChat) &&
       !policy.allows(CodexPermission.assignClients))) {
    return const <String, String>{};
  }

  final clients = await ref.watch(clientsProvider.future);
  final userIds = clients
      .map((client) => client.assignedToUserId)
      .whereType<String>()
      .where((uid) => uid.isNotEmpty)
      .toSet()
      .toList();
  if (userIds.isEmpty) return const <String, String>{};

  final names = <String, String>{};
  const batchSize = 100;
  const maxConcurrentBatches = 4;
  final batches = <List<String>>[
    for (var start = 0; start < userIds.length; start += batchSize)
      userIds.skip(start).take(batchSize).toList(),
  ];
  for (var start = 0; start < batches.length; start += maxConcurrentBatches) {
    final group = batches.skip(start).take(maxConcurrentBatches);
    final results = await Future.wait(group.map((ids) => db.from('chat_contacts')
        .select('firebase_uid,full_name,username')
        .inFilter('firebase_uid', ids)));
    for (final rows in results) {
      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw);
        final uid = row['firebase_uid']?.toString();
        if (uid == null || uid.isEmpty) continue;
        final fullName = row['full_name']?.toString().trim() ?? '';
        final username = row['username']?.toString().trim() ?? '';
        names[uid] = fullName.isNotEmpty
            ? fullName
            : (username.isNotEmpty ? username : 'موظف');
      }
    }
  }
  return names;
});

final clientAssigneeNamesProvider =
    FutureProvider.family<Map<String, String>, String>((ref, clientId) async {
  final db = ref.watch(supabaseClientProvider);
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (db == null || policy == null ||
      (!policy.allows(CodexPermission.viewChat) &&
       !policy.allows(CodexPermission.assignClients))) {
    return const <String, String>{};
  }

  // Resolve only people related to this client. Include both the current
  // assignee and every employee/actor retained in the assignment history.
  final clientFuture = ref.watch(clientByIdProvider(clientId).future);
  final historyFuture = ref.watch(clientAssignmentHistoryProvider(clientId).future);
  final related = await Future.wait<dynamic>([clientFuture, historyFuture]);
  final client = related[0] as Client?;
  final history = related[1] as List<Map<String, dynamic>>;
  final userIds = <String>{};
  final currentAssignee = client?.assignedToUserId;
  if (currentAssignee != null && currentAssignee.isNotEmpty) {
    userIds.add(currentAssignee);
  }
  for (final entry in history) {
    final employeeUid = entry['employee_uid']?.toString();
    final actorUid = entry['assigned_by_uid']?.toString();
    if (employeeUid != null && employeeUid.isNotEmpty) userIds.add(employeeUid);
    if (actorUid != null && actorUid.isNotEmpty) userIds.add(actorUid);
  }
  if (userIds.isEmpty) return const <String, String>{};

  final names = <String, String>{};
  try {
    final rows = await db.from('chat_contacts')
        .select('firebase_uid,full_name,username')
        .inFilter('firebase_uid', userIds.toList());
    for (final raw in rows) {
      final row = Map<String, dynamic>.from(raw);
      final uid = row['firebase_uid']?.toString();
      if (uid == null || uid.isEmpty) continue;
      final fullName = row['full_name']?.toString().trim() ?? '';
      final username = row['username']?.toString().trim() ?? '';
      names[uid] = fullName.isNotEmpty
          ? fullName
          : (username.isNotEmpty ? username : 'موظف');
    }
  } catch (_) {
    // Keep the page usable if the optional directory lookup is unavailable.
  }

  // Inactive employees are removed from chat_contacts. Owners can read
  // retained app_users rows directly; team viewers can use the existing
  // permission-checked directory RPC. Both paths are narrowed to this client's
  // historical IDs in memory, without exposing additional data to other roles.
  if (policy.allows(CodexPermission.manageUsers)) {
    try {
      final rows = await db.from('app_users')
          .select('firebase_uid,full_name')
          .inFilter('firebase_uid', userIds.toList());
      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw);
        final uid = row['firebase_uid']?.toString();
        final fullName = row['full_name']?.toString().trim() ?? '';
        if (uid != null && uid.isNotEmpty && fullName.isNotEmpty) {
          names[uid] = fullName;
        }
      }
    } catch (_) {
      // RLS remains authoritative; missing historical names use the UI fallback.
    }
  } else if (policy.allows(CodexPermission.viewTeam)) {
    try {
      final rows = await db.rpc('get_codex_employee_directory');
      for (final raw in rows) {
        final row = Map<String, dynamic>.from(raw);
        final uid = row['firebase_uid']?.toString();
        final fullName = row['full_name']?.toString().trim() ?? '';
        if (uid != null && userIds.contains(uid) && fullName.isNotEmpty) {
          names[uid] = fullName;
        }
      }
    } catch (_) {
      // Directory RPC is optional; preserve active directory labels.
    }
  }

  return names;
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
