import '../domain/client.dart';

abstract interface class ClientsRepository {
  Future<List<Client>> getClients();
  Future<void> saveClient(Client client);
  Future<void> deleteClient(String id);
}

/// In-memory fallback for development when Supabase is not configured.
class DemoClientsRepository implements ClientsRepository {
  // Intentionally empty: sample customer identities must never appear in a production build.
  final List<Client> _clients = [];
  @override
  Future<List<Client>> getClients() async => List.unmodifiable(_clients);
  @override
  Future<void> saveClient(Client client) async {
    final index = _clients.indexWhere((c) => c.id == client.id);
    if (index < 0) { _clients.add(client); } else { _clients[index] = client; }
  }
  @override
  Future<void> deleteClient(String id) async => _clients.removeWhere((c) => c.id == id);
}
