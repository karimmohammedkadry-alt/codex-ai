import '../domain/client.dart';

/// Contract for the persistent clients data source.
/// No in-memory or sample-data implementation is provided.
abstract interface class ClientsRepository {
  Future<List<Client>> getClients();
  Future<void> saveClient(Client client);
  Future<void> deleteClient(String id);
}
