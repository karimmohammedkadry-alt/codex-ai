import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'finance_panels.dart';

final erpProjectsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
  final rows = await client.from('projects')
      .select('id,name,description,status,priority,start_date,due_date,owner_uid,created_at')
      .order('created_at', ascending: false);
  return rows.map((row) => Map<String, dynamic>.from(row)).toList();
});

class ErpPage extends ConsumerWidget {
  const ErpPage({super.key});


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canViewProjects =
        (policy?.allows(CodexPermission.viewProjects) ?? false) ||
        (policy?.allows(CodexPermission.manageProjects) ?? false);
    // Do not query the projects table for Finance/Subscriptions-only users.
    final projects = canViewProjects ? ref.watch(erpProjectsProvider) : null;
    final canFinance = policy?.allows(CodexPermission.viewFinance) ?? false;
    // The database explicitly grants subscription managers scoped SELECT access.
    // Keep manager-only permission sets usable without granting unrelated subscription scope.
    final canSubscriptions =
        (policy?.allows(CodexPermission.viewSubscriptions) ?? false) ||
        (policy?.allows(CodexPermission.manageSubscriptions) ?? false);
    final modules = <_ErpModule>[
      if (canViewProjects) _ErpModule(codexText(context, 'ملخص المشروعات'), codexText(context, 'مؤشر سريع؛ إدارة التفاصيل من صفحة المشروعات'), Icons.account_tree_outlined, const Color(0xFF4F46E5)),
      if (canFinance) _ErpModule(codexText(context, 'المالية التشغيلية'), codexText(context, 'المدفوعات والتكاليف والمصروفات'), Icons.account_balance_wallet_outlined, const Color(0xFFD97706)),
      if (canSubscriptions) _ErpModule(codexText(context, 'اشتراكات العملاء'), codexText(context, 'الخدمات المتكررة ومواعيد التجديد'), Icons.autorenew_rounded, const Color(0xFF0D9488)),
    ];
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'المالية والتشغيل'), style: TextStyle(fontWeight: FontWeight.w900)),
          actions: const [],
        ),
        body: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 1250 ? 4 : width >= 850 ? 3 : width >= 520 ? 2 : 1;
          final padding = width >= 1000 ? 30.0 : width >= 560 ? 20.0 : 14.0;
          final projectCount = projects?.valueOrNull?.length;
          return ListView(
            padding: EdgeInsets.fromLTRB(padding, 18, padding, 32),
            children: [
              _ControlCenterHero(icon: Icons.account_balance_wallet_rounded, eyebrow: 'BUSINESS CONTROL CENTER', title: codexText(context, 'المالية والتشغيل'), subtitle: codexText(context, 'متابعة التحصيل والتكاليف والمصروفات واشتراكات العملاء من مساحة واحدة.')),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (context, summaryConstraints) {
                final compact = summaryConstraints.maxWidth < 420;
                final itemWidth = compact
                    ? (summaryConstraints.maxWidth - 10) / 2
                    : (summaryConstraints.maxWidth - 20) / 3;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    SizedBox(width: itemWidth, child: _ErpSummary(value: modules.length.toString(), label: codexText(context, 'وحدات حسب الصلاحية'), icon: Icons.widgets_outlined)),
                    if (canViewProjects) ...[
                      SizedBox(width: itemWidth, child: _ErpSummary(value: projects!.hasError ? codexText(context, 'غير متاح') : projects!.isLoading ? '…' : codexText(context, 'متاح'), label: codexText(context, 'اتصال المشروعات'), icon: Icons.cloud_done_outlined)),
                      SizedBox(width: itemWidth, child: _ErpSummary(value: projectCount?.toString() ?? '—', label: codexText(context, 'مشروعات ظاهرة'), icon: Icons.account_tree_outlined)),
                    ],
                  ],
                );
              }),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(child: Text(codexText(context, 'وحدات النظام'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
                if (canViewProjects) Text('${codexText(context, 'المشروعات')}: ' + (projectCount?.toString() ?? '…'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
              const SizedBox(height: 5),
              Text(codexText(context, canViewProjects
                  ? 'تُعرض بيانات كل وحدة وفق صلاحيات الحساب. حالة الاتصال المعروضة تخص تحميل المشروعات، ويمكن إعادة المحاولة عند حدوث خطأ.'
                  : 'تُعرض بيانات كل وحدة وفق صلاحيات الحساب.'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: modules.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: width < 520 ? 158 : 174),
                itemBuilder: (context, index) {
                  final module = modules[index];
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: theme.colorScheme.surface.withOpacity(.96), borderRadius: BorderRadius.circular(21), border: Border.all(color: theme.dividerColor.withOpacity(.65)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.025), blurRadius: 18, offset: const Offset(0, 7))]),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(width: 43, height: 43, decoration: BoxDecoration(color: module.color.withOpacity(.10), borderRadius: BorderRadius.circular(13)), child: Icon(module.icon, color: module.color)),

                      ]),
                      const Spacer(),
                      Text(module.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                      const SizedBox(height: 5),
                      Text(module.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10, height: 1.4)),
                    ]),
                  );
                },
              ),

              if (canFinance) ...[
                const SizedBox(height: 20),
                const _InvoiceOverviewPanel(),
                const SizedBox(height: 12),
                const ProjectFinancialsPanel(),
                const SizedBox(height: 12),
                const FinanceOperationsPanel(),
              ],
              if (canSubscriptions) ...[
                const SizedBox(height: 12),
                const SubscriptionsPanel(),
              ],
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(color: theme.colorScheme.surface.withOpacity(.95), borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor.withOpacity(.6))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 20),
                  SizedBox(width: 10),
                  Expanded(child: Text(codexText(context, 'تم تصميم مساحة العمل لطبيعة CODEX كشركة برمجيات: مشروعات، تحصيل، تكاليف، مصروفات، واشتراكات. لا تتضمن إدارة مخازن أو موردين أو مشتريات تقليدية.'), style: TextStyle(fontSize: 12, height: 1.6))),
                ]),
              ),
            ],
          );
        }),
      ),
    );
  }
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
  const _ErpModule(this.title, this.description, this.icon, this.color);
  final String title;
  final String description;
  final IconData icon;
  final Color color;
}


class _InvoiceOverviewPanel extends ConsumerStatefulWidget {
  const _InvoiceOverviewPanel();

  @override
  ConsumerState<_InvoiceOverviewPanel> createState() => _InvoiceOverviewPanelState();
}

class _InvoiceOverviewPanelState extends ConsumerState<_InvoiceOverviewPanel> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة');
    const pageSize = 500;
    final rows = <Map<String, dynamic>>[];
    for (var offset = 0;; offset += pageSize) {
      final page = await db.from('client_invoices')
          .select('id,invoice_number,status,total_amount,paid_amount,currency,due_date')
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
      if (page.length < pageSize) break;
    }
    return rows;
  }

  String _totals(List<Map<String, dynamic>> rows) {
    final totals = <String, double>{};
    for (final row in rows) {
      final status = row['status']?.toString();
      if (!['sent', 'partially_paid', 'overdue'].contains(status)) continue;
      final total = (row['total_amount'] as num?)?.toDouble() ?? 0;
      final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
      final balance = total - paid;
      if (balance <= 0) continue;
      final currency = (row['currency']?.toString() ?? 'EGP').toUpperCase();
      totals[currency] = (totals[currency] ?? 0) + balance;
    }
    if (totals.isEmpty) return '0.00 EGP';
    return totals.entries
        .map((entry) => '${entry.value.toStringAsFixed(2)} ${entry.key}')
        .join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(child: Padding(
            padding: EdgeInsets.all(18),
            child: Center(child: CircularProgressIndicator()),
          ));
        }
        if (snapshot.hasError) {
          return Card(child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(codexText(context, 'تعذر تحميل ملخص الفواتير. تحقق من الاتصال وحاول مرة أخرى.')),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => setState(() => _future = _load()),
                  icon: const Icon(Icons.refresh),
                  label: Text(codexText(context, 'إعادة المحاولة')),
                ),
              ),
            ]),
          ));
        }
        final rows = snapshot.data ?? [];
        final outstanding = rows.where((row) {
          if (!['sent', 'partially_paid', 'overdue'].contains(row['status'])) return false;
          final total = (row['total_amount'] as num?)?.toDouble() ?? 0;
          final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
          return total - paid > 0;
        }).toList();
        final today = DateTime.now().toIso8601String().substring(0, 10);
        final overdue = rows.where((row) {
          if (row['status'] == 'paid' || row['status'] == 'cancelled') return false;
          final total = (row['total_amount'] as num?)?.toDouble() ?? 0;
          final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
          if (total - paid <= 0) return false;
          if (row['status'] == 'overdue') return true;
          final due = row['due_date']?.toString();
          return due != null && due.isNotEmpty && due.compareTo(today) < 0;
        }).length;
        return Card(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(codexText(context, 'الفواتير والتحصيل'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
              IconButton(
                tooltip: codexText(context, 'تحديث'),
                onPressed: () => setState(() => _future = _load()),
                icon: const Icon(Icons.refresh),
              ),
              TextButton.icon(
                onPressed: () => context.push('/invoices'),
                icon: const Icon(Icons.open_in_new, size: 17),
                label: Text(codexText(context, 'فتح الفواتير')),
              ),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _ErpSummary(value: rows.length.toString(), label: codexText(context, 'إجمالي الفواتير'), icon: Icons.receipt_long_outlined),
              _ErpSummary(value: outstanding.length.toString(), label: codexText(context, 'فواتير مفتوحة'), icon: Icons.hourglass_bottom_rounded),
              _ErpSummary(value: overdue.toString(), label: codexText(context, 'متأخرة الاستحقاق'), icon: Icons.warning_amber_rounded),
            ]),
            const SizedBox(height: 10),
            Text('${codexText(context, 'إجمالي الرصيد المستحق')}: ${_totals(rows)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            if (rows.isEmpty)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(codexText(context, 'لا توجد فواتير مسجلة بعد.')),
              ),
          ]),
        ));
      },
    );
  }
}


class _ControlCenterHero extends StatelessWidget {
  const _ControlCenterHero({required this.icon, required this.eyebrow, required this.title, required this.subtitle});
  final IconData icon;
  final String eyebrow;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.14), blurRadius: 22, offset: const Offset(0, 9))],
    ),
    child: Row(children: [
      Container(width: 48, height: 48, decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.withOpacity(.18))), child: Icon(icon, color: Colors.white, size: 25)),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(eyebrow, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.4)),
      ])),
      const SizedBox(width: 6),
      const Icon(Icons.auto_awesome_rounded, color: Color(0xFFBBD0FF), size: 22),
    ]),
  );
}
