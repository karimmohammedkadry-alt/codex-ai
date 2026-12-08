import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/security/access_policy.dart';
import '../data/projects_repository.dart';
import 'projects_providers.dart';

class ProjectsPage extends ConsumerWidget {
  const ProjectsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final policy = ref.watch(accessPolicyProvider);
    final canManage = policy.valueOrNull?.allows(CodexPermission.manageProjects) == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة المشاريع'),
        actions: [
          IconButton(
            tooltip: 'تحديث المشاريع',
            onPressed: () => ref.invalidate(projectsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/projects/new'),
              icon: const Icon(Icons.add),
              label: const Text('مشروع جديد'),
            )
          : null,
      body: projects.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 46),
                const SizedBox(height: 12),
                const Text(
                  'تعذر تحميل المشاريع من قاعدة البيانات. تحقق من الاتصال وصلاحيات الوصول.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => ref.invalidate(projectsProvider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
        data: (items) {
          if (items.isEmpty) return _EmptyProjects(canManage: canManage);
          return ResponsiveContent(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 900) {
                  final columns = constraints.maxWidth >= 1300 ? 3 : 2;
                  return GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.75,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _ProjectCard(
                      project: items[index],
                      canManage: canManage,
                      onStatusChanged: (status) => _changeStatus(ref, context, items[index], status),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _ProjectCard(
                    project: items[index],
                    canManage: canManage,
                    onStatusChanged: (status) => _changeStatus(ref, context, items[index], status),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Future<void> _changeStatus(
    WidgetRef ref,
    BuildContext context,
    CodexProject project,
    CodexProjectStatus status,
  ) async {
    try {
      await ref.read(projectsActionsProvider).updateStatus(project.id, status);
      ref.invalidate(projectsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث حالة المشروع.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث المشروع: $error')),
        );
      }
    }
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.canManage,
    required this.onStatusChanged,
  });

  final CodexProject project;
  final bool canManage;
  final ValueChanged<CodexProjectStatus> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dateLabel = project.dueDate == null
        ? 'دون موعد تسليم'
        : 'التسليم: ${project.dueDate!.day}/${project.dueDate!.month}/${project.dueDate!.year}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  child: Icon(Icons.folder_outlined, color: colors.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    project.name,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (canManage)
                  PopupMenuButton<CodexProjectStatus>(
                    tooltip: 'تغيير حالة المشروع',
                    onSelected: onStatusChanged,
                    itemBuilder: (context) => [
                      for (final status in CodexProjectStatus.values)
                        PopupMenuItem(value: status, child: Text(status.label)),
                    ],
                  ),
              ],
            ),
            if ((project.description ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Expanded(
                child: Text(
                  project.description!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ] else
              const Spacer(),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(project.status.label),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text('أولوية ${project.priority.label}'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(dateLabel, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _EmptyProjects extends StatelessWidget {
  const _EmptyProjects({required this.canManage});

  final bool canManage;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.folder_open_outlined, size: 52, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 14),
                    const Text('لا توجد مشاريع مسجلة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      canManage
                          ? 'ابدأ بإنشاء أول مشروع، ثم أضف تفاصيله وتابع حالته.'
                          : 'ستظهر هنا المشاريع التي تملكها أو تمت إضافتك إليها.',
                      textAlign: TextAlign.center,
                    ),
                    if (canManage) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () => context.push('/projects/new'),
                        icon: const Icon(Icons.add),
                        label: const Text('إنشاء أول مشروع'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
