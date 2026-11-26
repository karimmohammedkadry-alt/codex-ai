import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/clients/data/clients_repository.dart';
import 'package:codex_system/features/clients/domain/client.dart';

void main() {
  test('demo repository starts empty and never seeds fictitious customer identities', () async {
    final clients = await DemoClientsRepository().getClients();
    expect(clients, isEmpty);
  });
  test('status labels are localized and assignment metadata is optional', () {
    const client = Client(id: 'x', name: 'x', company: 'x', phone: 'x', email: 'x', status: ClientStatus.converted, notes: 'x', assignedToUserId: 'employee-a');
    expect(client.statusLabel, 'تم التحويل');
    expect(client.assignedToUserId, 'employee-a');
    expect(ClientStatus.newLead.databaseValue, 'new');
    expect(ClientStatus.notInterested.databaseValue, 'not_interested');
  });
}
