import '../domain/client.dart';
import 'clients_repository.dart';

/// In-memory sample data. Changes are discarded when the app process ends.
class DemoClientsRepository implements ClientsRepository {
  final List<Client> _items = [
    const Client(
      id: 'demo-client-001',
      name: 'عميل تجريبي',
      company: 'شركة تجريبية',
      phone: '',
      email: '',
      status: ClientStatus.newLead,
      notes: 'سجل تجريبي — لا يمثل عميلاً حقيقياً.',
      source: 'demo',
    ),
  ];

  @override
  Future<List<Client>> getClients() async => List.unmodifiable(_items);

  @override
  Future<void> saveClient(Client client) async {
    final index = _items.indexWhere((item) => item.id == client.id);
    if (index == -1) {
      _items.add(client);
    } else {
      _items[index] = client;
    }
  }

  @override
  Future<void> deleteClient(String id) async {
    _items.removeWhere((item) => item.id == id);
  }
}
