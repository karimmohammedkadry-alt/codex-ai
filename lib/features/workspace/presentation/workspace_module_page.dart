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

  List<(String, String, IconData)> _metrics(BuildContext context) {
    final ar = _isArabic(context);
    return switch (module) {
      WorkspaceModule.finance => [
        (ar ? 'إجمالي الإيرادات' : 'Total revenue', '248,500', Icons.trending_up_outlined),
        (ar ? 'المصروفات' : 'Expenses', '83,200', Icons.trending_down_outlined),
        (ar ? 'صافي التشغيل' : 'Operating net', '165,300', Icons.account_balance_outlined),
        (ar ? 'فواتير معلقة' : 'Pending invoices', '12', Icons.receipt_long_outlined),
      ],
      WorkspaceModule.people => [
        (ar ? 'إجمالي الموظفين' : 'Employees', '24', Icons.groups_outlined),
        (ar ? 'حضور اليوم' : 'Present today', '21', Icons.how_to_reg_outlined),
        (ar ? 'طلبات إجازة' : 'Leave requests', '3', Icons.event_busy_outlined),
        (ar ? 'إجمالي الرواتب' : 'Payroll total', '156,000', Icons.payments_outlined),
      ],
      WorkspaceModule.chat => [
        (ar ? 'محادثات نشطة' : 'Active chats', '8', Icons.forum_outlined),
        (ar ? 'رسائل غير مقروءة' : 'Unread messages', '3', Icons.mark_chat_unread_outlined),
        (ar ? 'مجموعات الفريق' : 'Team groups', '4', Icons.groups_outlined),
        (ar ? 'ملفات مشتركة' : 'Shared files', '16', Icons.attach_file),
      ],
      WorkspaceModule.agents => [
        (ar ? 'مساعدون جاهزون' : 'Available agents', '4', Icons.smart_toy_outlined),
        (ar ? 'عمليات اليوم' : "Today's runs", '18', Icons.play_circle_outline),
        (ar ? 'بانتظار الموافقة' : 'Awaiting approval', '2', Icons.pending_actions_outlined),
        (ar ? 'معدل النجاح' : 'Success rate', '94%', Icons.verified_outlined),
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

  Widget _detailsPanel(BuildContext context) {
    final ar = _isArabic(context);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return switch (module) {
      WorkspaceModule.finance => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_t(context, 'ملخص التدفق المالي', 'Cash flow snapshot'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            Row(children: [Expanded(child: Text(_t(context, 'الإيرادات', 'Revenue'))), Text('74%', style: TextStyle(color: muted, fontWeight: FontWeight.w700))]),
            const SizedBox(height: 7),
            const LinearProgressIndicator(value: .74, minHeight: 8),
            const SizedBox(height: 14),
            Row(children: [Expanded(child: Text(_t(context, 'المصروفات', 'Expenses'))), Text('32%', style: TextStyle(color: muted, fontWeight: FontWeight.w700))]),
            const SizedBox(height: 7),
            const LinearProgressIndicator(value: .32, minHeight: 8),
            const SizedBox(height: 8),
            Text(_t(context, 'مؤشرات توضيحية وليست أرقامًا محاسبية معتمدة.', 'Illustrative indicators, not verified accounting figures.'), style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ]),
        ),
      ),
      WorkspaceModule.people => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_t(context, 'ملخص الحضور اليوم', "Today's attendance"), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Row(children: [Expanded(child: Text(_t(context, '21 من 24 موظفًا', '21 of 24 employees'))), Text('87.5%', style: TextStyle(color: muted, fontWeight: FontWeight.w700))]),
            const SizedBox(height: 8),
            const LinearProgressIndicator(value: .875, minHeight: 8),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_available_outlined),
              title: Text(_t(context, 'طلبات الإجازة للمراجعة', 'Leave requests to review')),
              subtitle: Text(_t(context, '3 طلبات توضيحية', '3 sample requests')),
              trailing: const Icon(Icons.chevron_right),
            ),
          ]),
        ),
      ),
      WorkspaceModule.chat => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const CircleAvatar(child: Icon(Icons.groups_outlined)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_t(context, 'فريق CODEX', 'CODEX Team'), style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(_t(context, 'معاينة محادثة جماعية', 'Group conversation preview'), style: theme.textTheme.bodySmall?.copyWith(color: muted)),
              ])),
              Icon(Icons.more_horiz, color: muted),
            ]),
            const Divider(height: 24),
            Align(
              alignment: ar ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                child: Text(_t(context, 'صباح الخير، تم الانتهاء من تحديث واجهة العملاء.', 'Good morning, the clients interface update is complete.')),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: ar ? Alignment.centerLeft : Alignment.centerRight,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: theme.colorScheme.primaryContainer, borderRadius: BorderRadius.circular(14)),
                child: Text(_t(context, 'ممتاز، سأراجع التعديلات اليوم.', "Great, I'll review the changes today.")),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: TextField(readOnly: true, decoration: InputDecoration(isDense: true, hintText: _t(context, 'اكتب رسالة...', 'Write a message...'), prefixIcon: const Icon(Icons.attach_file)))),
              const SizedBox(width: 8),
              IconButton(onPressed: null, icon: const Icon(Icons.send)),
            ]),
            const SizedBox(height: 4),
            Text(_t(context, 'إرسال الرسائل سيتاح بعد ربط خدمة المحادثات.', 'Sending messages will be enabled after the chat service is connected.'), style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ]),
        ),
      ),
      WorkspaceModule.agents => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_t(context, 'سجل التشغيل الأخير', 'Recent execution log'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            for (final entry in [
              (_t(context, 'مساعد التقارير', 'Reports assistant'), _t(context, 'اكتمل إنشاء ملخص الأداء', 'Performance summary generated'), Icons.check_circle_outline, theme.colorScheme.primary),
              (_t(context, 'مساعد المهام', 'Tasks assistant'), _t(context, 'ينتظر موافقة Owner', 'Waiting for Owner approval'), Icons.pending_outlined, theme.colorScheme.tertiary),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(entry.$3, color: entry.$4),
                title: Text(entry.$1),
                subtitle: Text(entry.$2),
              ),
            Text(_t(context, 'كل عملية ستخضع للصلاحيات وتسجيل التنفيذ، والعمليات الحساسة تتطلب موافقة.', 'Every run will be permission-checked and logged; sensitive actions require approval.'), style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ]),
        ),
      ),
    };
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
          final width = constraints.maxWidth;
          final maxWidth = width >= 1200 ? 1120.0 : width;
          final compact = width < 480;
          final horizontalPadding = compact ? 12.0 : 16.0;
          final columns = width >= 850 ? 4 : 2;
          final cardWidth = (maxWidth - horizontalPadding * 2 - (columns - 1) * 10) / columns;
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: maxWidth,
              child: ListView(
                padding: EdgeInsets.fromLTRB(horizontalPadding, 12, horizontalPadding, 24),
                children: [
                  Card(
                    color: theme.colorScheme.primaryContainer.withOpacity(.45),
                    child: Padding(
                      padding: EdgeInsets.all(compact ? 12 : 16),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(_icon, size: compact ? 24 : 28, color: theme.colorScheme.primary),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_t(context, 'تصميم الواجهة جاهز للمراجعة', 'Frontend layout ready for review'), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(_t(context, 'بيانات توضيحية فقط — لا يتم حفظ أي تغييرات في هذه المرحلة.', 'Sample data only — changes are not persisted in this phase.'), style: theme.textTheme.bodySmall),
                        ])),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final metric in metrics)
                      SizedBox(
                        width: cardWidth,
                        child: Card(child: Padding(
                          padding: EdgeInsets.all(compact ? 11 : 14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(metric.$3, color: theme.colorScheme.primary, size: compact ? 20 : 24),
                            SizedBox(height: compact ? 8 : 12),
                            Text(metric.$2, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text(metric.$1, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
                          ]),
                        )),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  if (compact) ...[
                    Text(_sectionTitle(context), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _showPreviewNotice(context),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(_actionLabel(context)),
                      ),
                    ),
                  ] else
                    Row(children: [
                      Expanded(child: Text(_sectionTitle(context), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                      OutlinedButton.icon(onPressed: () => _showPreviewNotice(context), icon: const Icon(Icons.add, size: 18), label: Text(_actionLabel(context))),
                    ]),
                  const SizedBox(height: 8),
                  for (final item in items)
                    Card(
                      child: Padding(
                        padding: EdgeInsets.all(compact ? 12 : 14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            CircleAvatar(
                              radius: compact ? 19 : 21,
                              backgroundColor: theme.colorScheme.primaryContainer,
                              child: Icon(item.$4, color: theme.colorScheme.primary, size: compact ? 19 : 21),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.$1, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 3),
                                Text(item.$2, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
                              ],
                            )),
                            if (!compact) ...[
                              const SizedBox(width: 8),
                              Flexible(child: Text(item.$3, textAlign: TextAlign.end, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700))),
                            ],
                          ]),
                          if (compact) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Text(item.$3, style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: theme.colorScheme.primary)),
                            ),
                          ],
                        ]),
                      ),
                    ),
                  const SizedBox(height: 12),
                  _detailsPanel(context),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
