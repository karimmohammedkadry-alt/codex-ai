import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/clients/domain/client.dart';

void main() {
  test('client status labels and database values are stable', () {
    const client = Client(
      id: 'client-1',
      name: 'عميل تجريبي',
      company: '',
      phone: '',
      email: '',
      status: ClientStatus.converted,
      notes: '',
      assignedToUserId: 'employee-a',
    );
    expect(client.statusLabel, 'تم التحويل');
    expect(client.assignedToUserId, 'employee-a');
    expect(ClientStatus.newLead.databaseValue, 'new');
    expect(ClientStatus.notInterested.databaseValue, 'not_interested');
  });
}
