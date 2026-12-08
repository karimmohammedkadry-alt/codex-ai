import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../data/clients_repository.dart';
import '../data/supabase_clients_repository.dart';
import '../domain/client.dart';

final clientsRepositoryProvider = Provider<ClientsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('اتصال Supabase غير متاح.');
  return SupabaseClientsRepository(client);
});
final clientsProvider = FutureProvider<List<Client>>((ref) => ref.watch(clientsRepositoryProvider).getClients());
final clientsActionsProvider = Provider<ClientsActions>((ref) => ClientsActions(ref));

class ClientsActions {
  ClientsActions(this.ref);
  final Ref ref;
  Future<void> save(Client client) async {
    await ref.read(clientsRepositoryProvider).saveClient(client);
    ref.invalidate(clientsProvider);
  }
  Future<void> delete(String id) async {
    await ref.read(clientsRepositoryProvider).deleteClient(id);
    ref.invalidate(clientsProvider);
  }
}
