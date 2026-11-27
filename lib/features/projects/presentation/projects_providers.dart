import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/providers/core_providers.dart';
import '../data/demo_projects_repository.dart';
import '../data/projects_repository.dart';
import '../domain/project.dart';

final projectsRepositoryProvider = Provider<ProjectsRepository>((ref) {
  if (AppConfig.useDemoData) return DemoProjectsRepository();
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase غير مهيأ.');
  return SupabaseProjectsRepository(client);
});
final projectsProvider = FutureProvider<List<CodexProject>>(
  (ref) => ref.watch(projectsRepositoryProvider).getProjects(),
);
final projectsActionsProvider = Provider<ProjectsActions>((ref) => ProjectsActions(ref));

class ProjectsActions {
  ProjectsActions(this.ref);
  final Ref ref;
  Future<void> save(CodexProject project) async {
    await ref.read(projectsRepositoryProvider).saveProject(project);
    ref.invalidate(projectsProvider);
  }
  Future<void> delete(String id) async {
    await ref.read(projectsRepositoryProvider).deleteProject(id);
    ref.invalidate(projectsProvider);
  }
}
