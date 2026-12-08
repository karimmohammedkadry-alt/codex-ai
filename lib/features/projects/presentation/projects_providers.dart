import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../data/projects_repository.dart';

final projectsRepositoryProvider = Provider<ProjectsRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase غير متاح.');
  return ProjectsRepository(client);
});

final projectsProvider = FutureProvider.autoDispose<List<CodexProject>>(
  (ref) => ref.watch(projectsRepositoryProvider).getProjects(),
);

final projectsActionsProvider = Provider<ProjectsRepository>(
  (ref) => ref.watch(projectsRepositoryProvider),
);
