import '../domain/crm_activity.dart';
import 'crm_repository.dart';

/// In-memory sample CRM timeline. Changes are discarded when the app process ends.
class DemoCrmRepository implements CrmRepository {
  final List<CrmActivity> _items = [
    CrmActivity(
      id: 'demo-crm-activity-001',
      clientId: 'demo-client-001',
      clientName: 'عميل تجريبي',
      title: 'متابعة أولية',
      description: 'نشاط توضيحي لاختبار سجل التواصل.',
      type: CrmActivityType.followUp,
      createdAt: DateTime.now(),
      followUpAt: DateTime.now().add(const Duration(days: 1)),
      status: CrmFollowUpStatus.pending,
      priority: CrmPriority.medium,
    ),
  ];

  @override
  Future<List<CrmActivity>> getActivities({String? clientId}) async {
    final items = clientId == null
        ? _items
        : _items.where((item) => item.clientId == clientId).toList();
    return List.unmodifiable(items);
  }

  @override
  Future<void> saveActivity(CrmActivity activity) async {
    final index = _items.indexWhere((item) => item.id == activity.id);
    if (index == -1) {
      _items.add(activity);
    } else {
      _items[index] = activity;
    }
  }

  @override
  Future<void> deleteActivity(String id) async {
    _items.removeWhere((item) => item.id == id);
  }
}
