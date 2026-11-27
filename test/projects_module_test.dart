import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/projects/domain/project.dart';

void main() {
  test('project states and priorities match persisted values', () {
    expect(ProjectStatus.planned.databaseValue, 'planned');
    expect(ProjectStatus.onHold.databaseValue, 'on_hold');
    expect(ProjectStatus.completed.label, 'مكتمل');
    expect(ProjectPriority.urgent.databaseValue, 'urgent');
  });
}
