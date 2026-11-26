import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/clients_repository.dart';
import '../domain/client.dart';

/// Demo-only until the approved backend integration phase.
/// Do not switch to remote storage without the matching security policies.
final clientsRepositoryProvider = Provider<ClientsRepository>((ref) => DemoClientsRepository());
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
