import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/projects/data/projects_repository.dart';

void main() {
  test('parses a persisted project row', () {
    final project = CodexProject.fromMap({
      'id': 'project-1',
      'name': 'CODEX rollout',
      'description': 'Internal platform work',
      'status': 'active',
      'priority': 'high',
      'start_date': '2026-12-01',
      'due_date': '2026-12-20',
      'owner_uid': 'owner-1',
      'created_by_uid': 'owner-1',
    });

    expect(project.id, 'project-1');
    expect(project.name, 'CODEX rollout');
    expect(project.status, CodexProjectStatus.active);
    expect(project.priority, CodexProjectPriority.high);
    expect(project.startDate, isNotNull);
    expect(project.dueDate, isNotNull);
    expect(project.ownerUid, 'owner-1');
  });

  test('uses safe defaults for unknown status and priority values', () {
    final project = CodexProject.fromMap({
      'id': 'project-2',
      'name': 'Unmapped',
      'description': null,
      'status': 'unknown',
      'priority': 'unknown',
      'start_date': null,
      'due_date': null,
      'owner_uid': 'owner-1',
      'created_by_uid': 'owner-1',
    });

    expect(project.status, CodexProjectStatus.planned);
    expect(project.priority, CodexProjectPriority.medium);
    expect(project.startDate, isNull);
    expect(project.dueDate, isNull);
  });

  test('database values match the live projects constraints', () {
    expect(CodexProjectStatus.onHold.databaseValue, 'on_hold');
    expect(CodexProjectStatus.completed.databaseValue, 'completed');
    expect(CodexProjectPriority.urgent.databaseValue, 'urgent');
  });
}
