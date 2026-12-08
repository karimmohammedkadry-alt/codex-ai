import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'finance_panels.dart';

final erpProjectsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  final rows = await client.from('projects')
      .select('id,name,description,status,priority,start_date,due_date,owner_uid,created_at')
      .order('created_at', ascending: false);
  return rows.map((row) => Map<String, dynamic>.from(row)).toList();
});

class ErpPage extends ConsumerWidget {
  const ErpPage({super.key});

  static const _modules = <_ErpModule>[
    _ErpModule('المشروعات', 'إدارة التنفيذ والمهام والتسليم', Icons.account_tree_outlined, Color(0xFF4F46E5), connected: true),
    _ErpModule('المالية التشغيلية', 'المدفوعات والتكاليف والمصروفات', Icons.account_balance_wallet_outlined, Color(0xFFD97706), connected: true),
    _ErpModule('اشتراكات العملاء', 'الخدمات المتكررة ومواعيد التجديد', Icons.autorenew_rounded, Color(0xFF0D9488), connected: true),
  ];

  Future<void> _createProject(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final description = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مشروع جديد'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'اسم المشروع', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: description, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'وصف المشروع', border: OutlineInputBorder())),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('إنشاء المشروع')),
          ],
        ),
      ),
    );
    if (accepted != true || name.text.trim().isEmpty) {
      name.dispose();
      description.dispose();
      return;
    }
    try {
      final client = ref.read(supabaseClientProvider);
      final uid = client?.auth.currentUser?.id;
      if (client == null || uid == null) throw StateError('يجب تسجيل الدخول أولاً.');
      await client.from('projects').insert({
        'name': name.text.trim(),
        'description': description.text.trim().isEmpty ? null : description.text.trim(),
        'status': 'planned',
        'priority': 'medium',
        'owner_uid': uid,
        'created_by_uid': uid,
      });
      ref.invalidate(erpProjectsProvider);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء المشروع وحفظه في قاعدة البيانات.')));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر إنشاء المشروع. تحقق من صلاحيات إدارة المشروعات.')));
    } finally {
      name.dispose();
      description.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final projects = ref.watch(erpProjectsProvider);
    final canManage = ref.watch(accessPolicyProvider).maybeWhen(
      data: (policy) => policy.allows(CodexPermission.manageProjects),
      orElse: () => false,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('نظام ERP', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if (canManage) Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilledButton.icon(
                onPressed: () => _createProject(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('مشروع جديد'),
              ),
            ),
          ],
        ),
        body: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 1250 ? 4 : width >= 850 ? 3 : width >= 520 ? 2 : 1;
          final padding = width >= 1000 ? 30.0 : width >= 560 ? 20.0 : 14.0;
          final projectCount = projects.valueOrNull?.length;
          return ListView(
            padding: EdgeInsets.fromLTRB(padding, 18, padding, 32),
            children: [
              Container(
                padding: EdgeInsets.all(width >= 600 ? 26 : 20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF08172E), Color(0xFF123E7D), Color(0xFF087FC3)]),
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [BoxShadow(color: const Color(0xFF1646C7).withOpacity(.15), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Row(children: [
                  Container(width: 54, height: 54, decoration: BoxDecoration(color: Colors.white.withOpacity(.13), borderRadius: BorderRadius.circular(17)), child: const Icon(Icons.account_tree_rounded, color: Colors.white, size: 28)),
                  const SizedBox(width: 14),
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('إدارة أعمال CODEX', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                    SizedBox(height: 6),
                    Text('إدارة مشروعات العملاء والمدفوعات والتكاليف والاشتراكات من مكان واحد.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 12, height: 1.5)),
                  ])),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [
                const Expanded(child: _ErpSummary(value: '3', label: 'وحدات تشغيلية', icon: Icons.widgets_outlined)),
                const SizedBox(width: 10),
                const Expanded(child: _ErpSummary(value: '3', label: 'وحدات متصلة', icon: Icons.cloud_done_outlined)),
                const SizedBox(width: 10),
                const Expanded(child: _ErpSummary(value: '0', label: 'وحدات غير مستخدمة', icon: Icons.check_circle_outline)),
              ]),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(child: Text('وحدات النظام', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
                Text('المشروعات: ' + (projectCount?.toString() ?? '…'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
              const SizedBox(height: 5),
              Text('المشروعات والمالية والاشتراكات متصلة بقاعدة البيانات. تظهر البيانات المالية فقط لمن لديه صلاحية صريحة.', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _modules.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: width < 520 ? 158 : 174),
                itemBuilder: (context, index) {
                  final module = _modules[index];
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: theme.colorScheme.surface.withOpacity(.96), borderRadius: BorderRadius.circular(21), border: Border.all(color: theme.dividerColor.withOpacity(.65)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.025), blurRadius: 18, offset: const Offset(0, 7))]),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(width: 43, height: 43, decoration: BoxDecoration(color: module.color.withOpacity(.10), borderRadius: BorderRadius.circular(13)), child: Icon(module.icon, color: module.color)),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(color: module.connected ? const Color(0xFFDCFCE7) : Colors.orange.withOpacity(.10), borderRadius: BorderRadius.circular(20)),
                          child: Text(module.connected ? 'متصل' : 'غير متصل', style: TextStyle(color: module.connected ? const Color(0xFF166534) : const Color(0xFF9A6700), fontSize: 9, fontWeight: FontWeight.w800)),
                        ),
                      ]),
                      const Spacer(),
                      Text(module.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                      const SizedBox(height: 5),
                      Text(module.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10, height: 1.4)),
                    ]),
                  );
                },
              ),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(child: Text('المشروعات', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
                IconButton(onPressed: () => ref.invalidate(erpProjectsProvider), icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث المشروعات'),
              ]),
              projects.when(
                loading: () => const Padding(padding: EdgeInsets.all(22), child: Center(child: CircularProgressIndicator())),
                error: (_, __) => Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor)),
                  child: const Text('تعذر تحميل المشروعات. تحقق من اتصال قاعدة البيانات وصلاحية projects.view.'),
                ),
                data: (items) => items.isEmpty
                  ? Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor)),
                      child: const Center(child: Text('لا توجد مشروعات مسجلة في قاعدة البيانات حتى الآن.')),
                    )
                  : Column(children: [
                      for (final item in items) _ProjectCard(project: item),
                    ]),
              ),
              if ((ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.viewFinance) ?? false) ||
                  (ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageFinance) ?? false)) ...[
                const SizedBox(height: 20),
                const ProjectFinancialsPanel(),
                const SizedBox(height: 12),
                const FinanceOperationsPanel(),
              ],
              if ((ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.viewSubscriptions) ?? false) ||
                  (ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSubscriptions) ?? false)) ...[
                const SizedBox(height: 12),
                const SubscriptionsPanel(),
              ],
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(color: theme.colorScheme.surface.withOpacity(.95), borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor.withOpacity(.6))),
                child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 20),
                  SizedBox(width: 10),
                  Expanded(child: Text('تم تصميم مساحة العمل لطبيعة CODEX كشركة برمجيات: مشروعات، تحصيل، تكاليف، مصروفات، واشتراكات. لا تتضمن إدارة مخازن أو موردين أو مشتريات تقليدية.', style: TextStyle(fontSize: 12, height: 1.6))),
                ]),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project});
  final Map<String, dynamic> project;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = switch (project['status']) {
      'active' => 'جاري التنفيذ',
      'on_hold' => 'متوقف مؤقتًا',
      'completed' => 'مكتمل',
      'cancelled' => 'ملغي',
      _ => 'مخطط',
    };
    final priority = switch (project['priority']) {
      'urgent' => 'عاجل',
      'high' => 'مرتفع',
      'low' => 'منخفض',
      _ => 'متوسط',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(17), border: Border.all(color: theme.dividerColor.withOpacity(.6))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(project['name'] as String? ?? 'مشروع بدون اسم', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
        if ((project['description'] as String? ?? '').isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(project['description'] as String, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _ProjectTag(label: status),
          _ProjectTag(label: 'الأولوية: ' + priority),
          if (project['due_date'] != null) _ProjectTag(label: 'التسليم: ' + (project['due_date'] as String)),
        ]),
      ]),
    );
  }
}

class _ProjectTag extends StatelessWidget {
  const _ProjectTag({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
    child: Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10, fontWeight: FontWeight.w700)),
  );
}

class _ErpSummary extends StatelessWidget {
  const _ErpSummary({required this.value, required this.label, required this.icon});
  final String value, label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface.withOpacity(.94), borderRadius: BorderRadius.circular(15), border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.55))),
    child: Column(children: [
      Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 7),
      Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 9)),
    ]),
  );
}

class _ErpModule {
  const _ErpModule(this.title, this.description, this.icon, this.color, {this.connected = false});
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final bool connected;
}
