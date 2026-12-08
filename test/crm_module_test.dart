import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/crm/domain/crm_activity.dart';

void main() {
  test('CRM activity types map to persisted database values', () {
    expect(CrmActivityType.call.databaseValue, 'call');
    expect(CrmActivityType.whatsapp.databaseValue, 'whatsapp');
    expect(CrmActivityType.email.databaseValue, 'email');
    expect(CrmActivityType.meeting.databaseValue, 'meeting');
  });

  test('CRM follow-up states map to persisted database values', () {
    expect(CrmFollowUpStatus.pending.databaseValue, 'pending');
    expect(CrmFollowUpStatus.completed.databaseValue, 'completed');
  });
}
