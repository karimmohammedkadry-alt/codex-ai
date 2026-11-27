import '../domain/project.dart';
import 'projects_repository.dart';

/// In-memory sample data. Changes are discarded when the app process ends.
class DemoProjectsRepository implements ProjectsRepository {
  final List<CodexProject> _items = [
    const CodexProject(
      id: 'demo-project-001',
      name: 'مشروع تجريبي',
      description: 'بيانات توضيحية لاختبار واجهة المشاريع.',
      status: ProjectStatus.active,
      priority: ProjectPriority.medium,
    ),
  ];

  @override
  Future<List<CodexProject>> getProjects() async => List.unmodifiable(_items);

  @override
  Future<void> saveProject(CodexProject project) async {
    final index = _items.indexWhere((item) => item.id == project.id);
    if (index == -1) {
      _items.add(project);
    } else {
      _items[index] = project;
    }
  }

  @override
  Future<void> deleteProject(String id) async {
    _items.removeWhere((item) => item.id == id);
  }
}
