import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/crm/data/crm_repository.dart';
import 'package:codex_system/features/crm/domain/crm_activity.dart';

void main() {
  test('CRM repository starts empty and supports activity lifecycle', () async {
    final repo = DemoCrmRepository();
    expect(await repo.getActivities(), isEmpty);
    expect(CrmActivityType.whatsapp.databaseValue, 'whatsapp');
    expect(CrmFollowUpStatus.completed.databaseValue, 'completed');
    final item = CrmActivity(id: 'test-1', clientId: 'client-1', clientName: 'عميل', title: 'اتصال', description: '', type: CrmActivityType.call, createdAt: DateTime(2026));
    await repo.saveActivity(item);
    expect((await repo.getActivities()).single.id, item.id);
    await repo.deleteActivity(item.id);
    expect(await repo.getActivities(), isEmpty);
    expect(CrmActivityType.whatsapp.databaseValue, 'whatsapp');
    expect(CrmFollowUpStatus.completed.databaseValue, 'completed');
  });
}
