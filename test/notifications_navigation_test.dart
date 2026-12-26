import 'package:flutter_test/flutter_test.dart';

import '../lib/features/notifications/data/notifications_repository.dart';

void main() {
  CodexNotification notification({
    String category = 'automation',
    String? relatedEntityType,
    String? relatedEntityId,
  }) {
    return CodexNotification(
      id: 'notification-id',
      title: 'Test notification',
      body: 'Test body',
      category: category,
      relatedEntityId: relatedEntityId,
      relatedEntityType: relatedEntityType,
      createdAt: DateTime.utc(2026, 12, 25),
    );
  }

  group('notificationRouteFor', () {
    test('routes task notices to the selected task when an ID exists', () {
      expect(
        notificationRouteFor(notification(
          category: 'task_due_soon',
          relatedEntityType: 'task',
          relatedEntityId: 'task-123',
        )),
        '/tasks?taskId=task-123',
      );
    });

    test('routes clients to their details page', () {
      expect(
        notificationRouteFor(notification(
          relatedEntityType: 'client',
          relatedEntityId: 'client-123',
        )),
        '/clients/client-123',
      );
    });

    test('routes finance and contract notices to their owning modules', () {
      expect(
        notificationRouteFor(notification(relatedEntityType: 'payment')),
        '/invoices',
      );
      expect(
        notificationRouteFor(notification(relatedEntityType: 'contract')),
        '/contracts',
      );
    });

    test('routes legacy task notices by category', () {
      expect(
        notificationRouteFor(notification(category: 'task_overdue')),
        '/tasks',
      );
    });

    test('leaves unknown notification types in the notification center', () {
      expect(
        notificationRouteFor(notification(relatedEntityType: 'unknown_entity')),
        isNull,
      );
    });
  });
}
