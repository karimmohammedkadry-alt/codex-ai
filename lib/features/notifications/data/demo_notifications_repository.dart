import 'notifications_repository.dart';

/// In-memory sample data. Changes are discarded when the app process ends.
class DemoNotificationsRepository implements NotificationsRepository {
  final List<CodexNotification> _items = [
    CodexNotification(
      id: 'demo-notification-001',
      title: 'مرحباً بك في وضع التجربة',
      body: 'هذه بيانات توضيحية، ولن يتم حفظ التغييرات في قاعدة بيانات.',
      category: 'demo',
      createdAt: DateTime.now(),
    ),
  ];

  @override
  Future<List<CodexNotification>> getNotifications() async =>
      List.unmodifiable(_items);

  @override
  Future<void> markRead(String id) async {
    final index = _items.indexWhere((item) => item.id == id);
    if (index == -1) return;
    final current = _items[index];
    _items[index] = CodexNotification(
      id: current.id,
      title: current.title,
      body: current.body,
      category: current.category,
      createdAt: current.createdAt,
      relatedEntityType: current.relatedEntityType,
      relatedEntityId: current.relatedEntityId,
      readAt: current.readAt ?? DateTime.now(),
    );
  }

  @override
  Future<void> markAllRead() async {
    for (var index = 0; index < _items.length; index++) {
      final current = _items[index];
      if (!current.isRead) {
        _items[index] = CodexNotification(
          id: current.id,
          title: current.title,
          body: current.body,
          category: current.category,
          createdAt: current.createdAt,
          relatedEntityType: current.relatedEntityType,
          relatedEntityId: current.relatedEntityId,
          readAt: DateTime.now(),
        );
      }
    }
  }
}
