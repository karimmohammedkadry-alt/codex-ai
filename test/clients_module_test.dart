import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/clients/domain/client.dart';

void main() {
  test('client status values map to persisted database values', () {
    expect(ClientStatus.newLead.databaseValue, 'new');
    expect(ClientStatus.contacted.databaseValue, 'contacted');
    expect(ClientStatus.qualified.databaseValue, 'qualified');
    expect(ClientStatus.converted.databaseValue, 'converted');
    expect(ClientStatus.notInterested.databaseValue, 'not_interested');
  });

  test('client model keeps assignment metadata optional', () {
    const client = Client(
      id: 'client-id',
      name: 'Company contact',
      company: 'Company',
      phone: '',
      email: '',
      status: ClientStatus.converted,
      notes: '',
    );
    expect(client.assignedToUserId, isNull);
  });
}
