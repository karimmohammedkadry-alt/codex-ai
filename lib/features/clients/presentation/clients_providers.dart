import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/clients_repository.dart';
import '../domain/client.dart';

/// Fails closed until the persistent Supabase repository is implemented.
final clientsRepositoryProvider = Provider<ClientsRepository>((ref) {
  throw StateError('مصدر بيانات العملاء الدائم غير متصل بعد.');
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
