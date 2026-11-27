import 'package:flutter/material.dart';

enum WorkspaceModule { finance, people, chat, agents }

class WorkspaceModulePage extends StatelessWidget {
  const WorkspaceModulePage({required this.module, super.key});
  final WorkspaceModule module;

  bool _isArabic(BuildContext context) => Localizations.localeOf(context).languageCode == 'ar';
  String _t(BuildContext context, String ar, String en) => _isArabic(context) ? ar : en;

  String _title(BuildContext context) => switch (module) {
    WorkspaceModule.finance => _t(context, 'الإدارة المالية', 'Finance'),
    WorkspaceModule.people => _t(context, 'الموارد البشرية', 'Human Resources'),
    WorkspaceModule.chat => _t(context, 'CODEX Chat', 'CODEX Chat'),
    WorkspaceModule.agents => _t(context, 'مساعدو CODEX AI', 'CODEX AI Agents'),
  };

  IconData get _icon => switch (module) {
    WorkspaceModule.finance => Icons.account_balance_wallet_outlined,
    WorkspaceModule.people => Icons.badge_outlined,
    WorkspaceModule.chat => Icons.forum_outlined,
    WorkspaceModule.agents => Icons.smart_toy_outlined,
  };

  List<(String, String, String, IconData)> _metrics(BuildContext context) {
    final ar = _isArabic(context);
    return switch (module) {
      WorkspaceModule.finance => [
        (ar ? 'إجمالي الإيرادات' : 'Total revenue', '248,500', Icons.trending_up_outlined, Icons.trending_up_outlined),
        (ar ? 'المصروفات' : 'Expenses', '83,200', Icons.trending_down_outlined, Icons.trending_down_outlined),
        (ar ? 'صافي التشغيل' : 'Operating net', '165,300', Icons.account_balance_outlined, Icons.account_balance_outlined),
        (ar ? 'فواتير معلقة' : 'Pending invoices', '12', Icons.receipt_long_outlined, Icons.receipt_long_outlined),
      ],
      WorkspaceModule.people => [
        (ar ? 'إجمالي الموظفين' : 'Employees', '24', Icons.groups_outlined, Icons.groups_outlined),
        (ar ? 'حضور اليوم' : 'Present today', '21', Icons.how_to_reg_outlined, Icons.how_to_reg_outlined),
        (ar ? 'طلبات إجازة' : 'Leave requests', '3', Icons.event_busy_outlined, Icons.event_busy_outlined),
        (ar ? 'إجمالي الرواتب' : 'Payroll total', '156,000', Icons.payments_outlined, Icons.payments_outlined),
      ],
      WorkspaceModule.chat => [
        (ar ? 'محادثات نشطة' : 'Active chats', '8', Icons.forum_outlined, Icons.forum_outlined),
        (ar ? 'رسائل غير مقروءة' : 'Unread messages', '3', Icons.mark_chat_unread_outlined, Icons.mark_chat_unread_outlined),
        (ar ? 'مجموعات الفريق' : 'Team groups', '4', Icons.groups_outlined, Icons.groups_outlined),
        (ar ? 'ملفات مشتركة' : 'Shared files', '16', Icons.attach_file, Icons.attach_file),
      ],
      WorkspaceModule.agents => [
        (ar ? 'مساعدون جاهزون' : 'Available agents', '4', Icons.smart_toy_outlined, Icons.smart_toy_outlined),
        (ar ? 'عمليات اليوم' : "Today's runs", '18', Icons.play_circle_outline, Icons.play_circle_outline),
        (ar ? 'بانتظار الموافقة' : 'Awaiting approval', '2', Icons.pending_actions_outlined, Icons.pending_actions_outlined),
        (ar ? 'معدل النجاح' : 'Success rate', '94%', Icons.verified_outlined, Icons.verified_outlined),
      ],
    };
  }

  List<(String, String, String, IconData)> _items(BuildContext context) {
    final ar = _isArabic(context);
    return switch (module) {
      WorkspaceModule.finance => [
        (ar ? 'فاتورة تصميم موقع' : 'Website design invoice', ar ? 'عميل تجريبي • مستحقة خلال 5 أيام' : 'Sample client • Due in 5 days', '12,500 EGP', Icons.receipt_long_outlined),
        (ar ? 'اشتراك أدوات العمل' : 'Business tools subscription', ar ? 'مصروف تشغيلي • هذا الأسبوع' : 'Operating expense • This week', '2,400 EGP', Icons.credit_card_outlined),
        (ar ? 'دفعة مشروع متجر' : 'Store project payment', ar ? 'دفعة مستلمة • هذا الشهر' : 'Payment received • This month', '18,000 EGP', Icons.payments_outlined),
      ],
      WorkspaceModule.people => [
        (ar ? 'أحمد محمد' : 'Ahmed Mohamed', ar ? 'تطوير البرمجيات • دوام كامل' : 'Software development • Full time', ar ? 'نشط' : 'Active', Icons.person_outline),
        (ar ? 'سارة علي' : 'Sara Ali', ar ? 'التصميم • دوام كامل' : 'Design • Full time', ar ? 'نشط' : 'Active', Icons.person_outline),
        (ar ? 'محمود حسن' : 'Mahmoud Hassan', ar ? 'خدمة العملاء • دوام جزئي' : 'Customer support • Part time', ar ? 'إجازة' : 'On leave', Icons.person_outline),
      ],
      WorkspaceModule.chat => [
        (ar ? 'فريق CODEX' : 'CODEX Team', ar ? 'مريم: تم تحديث واجهة العملاء' : 'Mariam: Clients interface updated', ar ? '10:42 ص' : '10:42 AM', Icons.groups_outlined),
        (ar ? 'مشروع المتجر' : 'Store project', ar ? 'أنت: أرسلت ملفات المراجعة' : 'You: Shared the review files', ar ? 'أمس' : 'Yesterday', Icons.shopping_bag_outlined),
        (ar ? 'أحمد محمد' : 'Ahmed Mohamed', ar ? 'هل يمكن مراجعة المهمة؟' : 'Can you review the task?', ar ? 'الأحد' : 'Sunday', Icons.person_outline),
      ],
      WorkspaceModule.agents => [
        (ar ? 'مساعد التقارير' : 'Reports assistant', ar ? 'يلخص مؤشرات الأداء ويجهز التقارير' : 'Summarizes KPIs and prepares reports', ar ? 'جاهز' : 'Ready', Icons.analytics_outlined),
        (ar ? 'مساعد CRM' : 'CRM assistant', ar ? 'يقترح مواعيد المتابعة وينظم العملاء' : 'Suggests follow-ups and organizes leads', ar ? 'جاهز' : 'Ready', Icons.handshake_outlined),
        (ar ? 'مساعد المهام' : 'Tasks assistant', ar ? 'يرتب الأولويات ويرصد التأخير' : 'Organizes priorities and flags overdue work', ar ? 'يتطلب موافقة' : 'Approval required', Icons.task_alt_outlined),
      ],
    };
  }

  String _sectionTitle(BuildContext context) => switch (module) {
    WorkspaceModule.finance => _t(context, 'أحدث الحركات المالية', 'Recent transactions'),
    WorkspaceModule.people => _t(context, 'فريق العمل', 'Team members'),
    WorkspaceModule.chat => _t(context, 'المحادثات الأخيرة', 'Recent conversations'),
    WorkspaceModule.agents => _t(context, 'المساعدون المتاحون', 'Available agents'),
  };

  String _actionLabel(BuildContext context) => switch (module) {
    WorkspaceModule.finance => _t(context, 'إضافة حركة', 'Add transaction'),
    WorkspaceModule.people => _t(context, 'إضافة موظف', 'Add employee'),
    WorkspaceModule.chat => _t(context, 'محادثة جديدة', 'New conversation'),
    WorkspaceModule.agents => _t(context, 'إنشاء مساعد', 'Create agent'),
  };

  void _showPreviewNotice(BuildContext context) {
    final ar = _isArabic(context);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(ar ? 'واجهة معاينة' : 'Frontend preview'),
        content: Text(ar
            ? 'تم تجهيز شكل الشاشة. سيتم تفعيل الحفظ والعمليات الفعلية وربط البيانات في مراحل Backend والتكامل، ولا يتم حفظ هذه البيانات التوضيحية.'
            : 'This screen layout is ready for review. Saving, live operations, and data integration will be enabled in the Backend and integration phases. These sample values are not saved.'),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(ar ? 'حسنًا' : 'Got it'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = _isArabic(context);
    final theme = Theme.of(context);
    final metrics = _metrics(context);
    final items = _items(context);
    return Directionality(
      textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(_title(context)), actions: [
          IconButton(onPressed: () => _showPreviewNotice(context), tooltip: _t(context, 'حالة الواجهة', 'Preview status'), icon: const Icon(Icons.info_outline)),
        ]),
        body: LayoutBuilder(builder: (context, constraints) {
          final maxWidth = constraints.maxWidth >= 1200 ? 1120.0 : constraints.maxWidth;
          final columns = constraints.maxWidth >= 850 ? 4 : constraints.maxWidth >= 560 ? 2 : 2;
          final cardWidth = (maxWidth - 32 - (columns - 1) * 10) / columns;
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: maxWidth,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    color: theme.colorScheme.primaryContainer.withOpacity(.45),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(children: [
                        Icon(_icon, size: 28, color: theme.colorScheme.primary),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_t(context, 'تصميم الواجهة جاهز للمراجعة', 'Frontend layout ready for review'), style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(_t(context, 'بيانات توضيحية فقط — لا يتم حفظ أي تغييرات في هذه المرحلة.', 'Sample data only — changes are not persisted in this phase.'), style: theme.textTheme.bodySmall),
                        ])),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final metric in metrics)
                      SizedBox(
                        width: cardWidth,
                        child: Card(child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(metric.$4, color: theme.colorScheme.primary),
                            const SizedBox(height: 12),
                            Text(metric.$2, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text(metric.$1, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                          ]),
                        )),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: Text(_sectionTitle(context), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                    OutlinedButton.icon(onPressed: () => _showPreviewNotice(context), icon: const Icon(Icons.add, size: 18), label: Text(_actionLabel(context))),
                  ]),
                  const SizedBox(height: 8),
                  for (final item in items)
                    Card(child: ListTile(
                      leading: CircleAvatar(backgroundColor: theme.colorScheme.primaryContainer, child: Icon(item.$4, color: theme.colorScheme.primary)),
                      title: Text(item.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(item.$2),
                      trailing: Text(item.$3, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                    )),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
