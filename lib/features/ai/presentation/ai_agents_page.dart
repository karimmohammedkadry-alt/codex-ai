import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/providers/core_providers.dart';
import 'ai_agent_console_dialog.dart';
import 'ai_operations_dashboard_panel.dart';

class AiAgentsPage extends ConsumerWidget {
  const AiAgentsPage({super.key});

  Future<void> _openConsole(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AiAgentConsoleDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canView = policy?.allows(CodexPermission.viewAi) == true ||
        policy?.allows(CodexPermission.manageAi) == true;
    final canManage = policy?.allows(CodexPermission.manageAi) == true;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(codexText(context, 'AI Agents & Runs'), style: const TextStyle(fontWeight: FontWeight.w900)),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [theme.colorScheme.primary.withOpacity(.16), theme.colorScheme.surface],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.12), borderRadius: BorderRadius.circular(17)),
                child: Icon(Icons.smart_toy_outlined, color: theme.colorScheme.primary, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(codexText(context, 'إدارة الوكلاء الذكيين'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 5),
                Text(codexText(context, 'إدارة تعريفات الوكلاء، مراجعة عمليات التشغيل، الأدوات، والموافقات من وحدة تحكم واحدة.'), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.45)),
              ])),
            ]),
          ),
          if (canView) ...[
            const SizedBox(height: 18),
            const AiOperationsDashboardPanel(),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.history_rounded, color: theme.colorScheme.primary),
                    const SizedBox(width: 9),
                    Expanded(child: Text(codexText(context, 'الوكلاء وسجل التشغيل'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 8),
                  Text(codexText(context, 'تفتح وحدة التحكم القائمة الكاملة للوكلاء وسجل التشغيل وتفاصيل استدعاءات الأدوات والموافقات.'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => _openConsole(context),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text(codexText(context, canManage ? 'فتح وحدة تحكم الوكلاء' : 'عرض الوكلاء وعمليات التشغيل')),
                  ),
                ]),
              ),
            ),
          ] else
            Card(child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(codexText(context, 'ليس لديك صلاحية الوصول إلى AI Agents.'), textAlign: TextAlign.center),
            )),
        ],
      ),
    );
  }
}
