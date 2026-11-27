import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/crm/domain/crm_activity.dart';

void main() {
  test('CRM activity enums map to the persisted database values', () {
    expect(CrmActivityType.whatsapp.databaseValue, 'whatsapp');
    expect(CrmActivityType.followUp.databaseValue, 'follow_up');
    expect(CrmFollowUpStatus.completed.databaseValue, 'completed');
    expect(CrmPriority.high.databaseValue, 'high');
  });
}
