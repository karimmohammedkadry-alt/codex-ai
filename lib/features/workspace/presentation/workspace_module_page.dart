import 'package:flutter/material.dart';

import '../../hr/presentation/hr_module_page.dart';

enum WorkspaceModule { finance, people, chat, agents }

class WorkspaceModulePage extends StatefulWidget {
  const WorkspaceModulePage({required this.module, super.key});
  final WorkspaceModule module;

  @override
  State<WorkspaceModulePage> createState() => _WorkspaceModulePageState();
}

class _WorkspaceModulePageState extends State<WorkspaceModulePage> {
  final _searchController = TextEditingController();
  final _messageController = TextEditingController();
  final List<_WorkspaceEntry> _sessionEntries = [];
  final Map<String, List<String>> _conversationMessages = {};
  final List<String> _sessionRuns = [];
  String _search = '';
  String? _selectedConversation;
  final Set<int> _approvedLeaveRequests = {};
  final Set<String> _approvalRequests = {};
  final Set<String> _readConversations = {};
  String _invoiceFilter = 'All';
  String _hrFilter = 'All';

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String ar, String en) => _ar ? ar : en;

  @override
  void dispose() {
    _searchController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  String get _title => switch (widget.module) {
    WorkspaceModule.finance => _t('الإدارة المالية', 'Finance'),
    WorkspaceModule.people => _t('الموارد البشرية', 'Human Resources'),
    WorkspaceModule.chat => 'CODEX Chat',
    WorkspaceModule.agents => _t('مساعدو CODEX AI', 'CODEX AI Agents'),
  };

  List<String> get _tabs => switch (widget.module) {
    WorkspaceModule.finance => [_t('نظرة عامة', 'Overview'), _t('الحركات', 'Transactions'), _t('الفواتير', 'Invoices')],
    WorkspaceModule.people => [_t('الموارد البشرية', 'Human Resources')],
    WorkspaceModule.chat => [_t('المحادثات', 'Conversations'), _t('الفريق', 'Team')],
    WorkspaceModule.agents => [_t('المساعدون', 'Agents'), _t('سجل التشغيل', 'Run history')],
  };

  List<_WorkspaceEntry> get _entries {
    final base = switch (widget.module) {
      WorkspaceModule.finance => [
        _WorkspaceEntry(_t('فاتورة تصميم موقع', 'Website design invoice'), _t('عميل تجريبي • مستحقة خلال 5 أيام', 'Sample client • Due in 5 days'), '12,500 EGP', Icons.receipt_long_outlined),
        _WorkspaceEntry(_t('اشتراك أدوات العمل', 'Business tools subscription'), _t('مصروف تشغيلي • هذا الأسبوع', 'Operating expense • This week'), '2,400 EGP', Icons.credit_card_outlined),
        _WorkspaceEntry(_t('دفعة مشروع متجر', 'Store project payment'), _t('دفعة مستلمة • هذا الشهر', 'Payment received • This month'), '18,000 EGP', Icons.payments_outlined),
      ],
      WorkspaceModule.people => [
        _WorkspaceEntry('أحمد محمد', _t('تطوير البرمجيات • دوام كامل', 'Software development • Full time'), _t('نشط', 'Active'), Icons.person_outline),
        _WorkspaceEntry('سارة علي', _t('التصميم • دوام كامل', 'Design • Full time'), _t('نشط', 'Active'), Icons.person_outline),
        _WorkspaceEntry('محمود حسن', _t('خدمة العملاء • دوام جزئي', 'Customer support • Part time'), _t('إجازة', 'On leave'), Icons.person_outline),
      ],
      WorkspaceModule.chat => [
        _WorkspaceEntry(_t('فريق CODEX', 'CODEX Team'), _t('مريم: تم تحديث واجهة العملاء', 'Mariam: Clients interface updated'), _t('10:42 ص', '10:42 AM'), Icons.groups_outlined),
        _WorkspaceEntry(_t('مشروع المتجر', 'Store project'), _t('أنت: أرسلت ملفات المراجعة', 'You: Shared the review files'), _t('أمس', 'Yesterday'), Icons.shopping_bag_outlined),
        _WorkspaceEntry('أحمد محمد', _t('هل يمكن مراجعة المهمة؟', 'Can you review the task?'), _t('الأحد', 'Sunday'), Icons.person_outline),
      ],
      WorkspaceModule.agents => [
        _WorkspaceEntry(_t('مساعد التقارير', 'Reports assistant'), _t('يلخص مؤشرات الأداء ويجهز التقارير', 'Summarizes KPIs and prepares reports'), _t('جاهز', 'Ready'), Icons.analytics_outlined),
        _WorkspaceEntry(_t('مساعد CRM', 'CRM assistant'), _t('يقترح مواعيد المتابعة وينظم العملاء', 'Suggests follow-ups and organizes leads'), _t('جاهز', 'Ready'), Icons.handshake_outlined),
        _WorkspaceEntry(_t('مساعد المهام', 'Tasks assistant'), _t('يرتب الأولويات ويرصد التأخير', 'Organizes priorities and flags overdue work'), _t('موافقة مطلوبة', 'Approval required'), Icons.task_alt_outlined),
      ],
    };
    return [...base, ..._sessionEntries];
  }

  List<_WorkspaceEntry> get _visibleEntries {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return _entries;
    return _entries.where((entry) => '${entry.title} ${entry.subtitle} ${entry.value}'.toLowerCase().contains(query)).toList();
  }

  String get _primaryAction => switch (widget.module) {
    WorkspaceModule.finance => _t('إضافة حركة', 'Add transaction'),
    WorkspaceModule.people => _t('إضافة موظف', 'Add employee'),
    WorkspaceModule.chat => _t('محادثة جديدة', 'New conversation'),
    WorkspaceModule.agents => _t('إنشاء مساعد', 'Create agent'),
  };

  Future<void> _addEntry() async {
    final titleController = TextEditingController();
    final detailController = TextEditingController();
    final amountController = TextEditingController();
    final isFinance = widget.module == WorkspaceModule.finance;
    final isAgent = widget.module == WorkspaceModule.agents;
    final result = await showDialog<_WorkspaceEntry>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_primaryAction),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: titleController, autofocus: true, decoration: InputDecoration(labelText: _t('الاسم', 'Name'))),
            const SizedBox(height: 10),
            TextField(controller: detailController, decoration: InputDecoration(labelText: isFinance ? _t('الوصف', 'Description') : _t('التفاصيل', 'Details'))),
            if (isFinance) ...[
              const SizedBox(height: 10),
              TextField(controller: amountController, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: _t('القيمة (EGP)', 'Amount (EGP)'))),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(_t('إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () {
              final name = titleController.text.trim();
              final amount = double.tryParse(amountController.text.trim());
              if (name.isEmpty) {
                _notice(_t('اكتب الاسم أولًا', 'Enter a name first'));
                return;
              }
              if (isFinance && (amount == null || amount <= 0)) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text(_t('أدخل مبلغًا صحيحًا أكبر من صفر', 'Enter a valid amount greater than zero'))));
                return;
              }
              Navigator.pop(dialogContext, _WorkspaceEntry(
                name,
                detailController.text.trim().isEmpty ? _t('تمت الإضافة في جلسة المعاينة', 'Added in this preview session') : detailController.text.trim(),
                isFinance ? '${amountController.text.trim()} EGP' : _t('جديد', 'New'),
                isFinance ? Icons.receipt_long_outlined : isAgent ? Icons.smart_toy_outlined : Icons.person_outline,
              ));
            },
            child: Text(_t('إضافة', 'Add')),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      titleController.dispose();
      detailController.dispose();
      amountController.dispose();
    });
    if (result != null && mounted) {
      setState(() {
        _sessionEntries.insert(0, result);
        if (widget.module == WorkspaceModule.chat) _selectedConversation = result.title;
      });
      _notice(_t('تمت الإضافة مؤقتًا لهذه الجلسة فقط', 'Added temporarily for this session only'));
    }
  }

  Future<void> _showEntryDetails(_WorkspaceEntry entry) => showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(entry.title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(entry.subtitle),
        const SizedBox(height: 12),
        Text(entry.value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        if (widget.module == WorkspaceModule.agents) ...[
          const Divider(height: 24),
          _detailLine(_t('الأدوات', 'Tools'), entry.title.contains('Reports')
              ? _t('قراءة مؤشرات الأداء • إنشاء ملخصات', 'Read KPIs • Prepare summaries')
              : entry.title.contains('CRM')
                  ? _t('قراءة العملاء • اقتراح المتابعات', 'Read clients • Suggest follow-ups')
                  : _t('قراءة المهام • ترتيب الأولويات', 'Read tasks • Prioritize work')),
          _detailLine(_t('الصلاحيات', 'Permissions'), entry.title.contains('Tasks')
              ? _t('مقيدة — تتطلب موافقة Owner', 'Restricted — Owner approval required')
              : _t('قراءة فقط في المعاينة', 'Read-only in preview')),
          _detailLine(_t('الموافقة', 'Approval'), entry.title.contains('Tasks')
              ? _t('مطلوبة قبل التشغيل', 'Required before execution')
              : _t('غير مطلوبة للتشغيل التجريبي', 'Not required for demo run')),
          _detailLine(_t('سجل التدقيق', 'Audit history'), _t('لا يوجد سجل فعلي — بيانات توضيحية', 'No live audit log — illustrative only')),
        ],
        if (widget.module == WorkspaceModule.people) ...[
          const Divider(height: 24),
          _detailLine(_t('القسم', 'Department'), entry.title == 'أحمد محمد' ? _t('تطوير البرمجيات', 'Software development') : entry.title == 'سارة علي' ? _t('التصميم', 'Design') : _t('خدمة العملاء', 'Customer support')),
          _detailLine(_t('نوع التعاقد', 'Employment type'), entry.title == 'محمود حسن' ? _t('دوام جزئي', 'Part time') : _t('دوام كامل', 'Full time')),
          _detailLine(_t('الحالة', 'Status'), entry.value),
          _detailLine(_t('الوردية', 'Shift'), _t('09:00 ص – 05:00 م', '09:00 AM – 05:00 PM')),
          _detailLine(_t('الحضور هذا الشهر', 'Attendance this month'), _t('20 يومًا مسجلًا', '20 days recorded')),
          _detailLine(_t('الملفات', 'Documents'), _t('عقد العمل • بيانات الموظف (معاينة)', 'Employment contract • Employee record (preview)')),
        ],
        const SizedBox(height: 8),
        Text(_t('هذه تفاصيل توضيحية داخل المعاينة فقط، وليست سجلًا محفوظًا.', 'These are illustrative preview details, not a persisted record.')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(_t('إغلاق', 'Close')))],
    ),
  );

  Widget _detailLine(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 118, child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
      Expanded(child: Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
    ]),
  );

  void _notice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _sendMessage() {
    final message = _messageController.text.trim();
    if (message.isEmpty) return;
    final conversation = _selectedConversation ?? _t('فريق CODEX', 'CODEX Team');
    setState(() {
      _conversationMessages.putIfAbsent(conversation, () => []).add(message);
      _messageController.clear();
    });
  }

  void _runAgent(String name) {
    setState(() => _sessionRuns.insert(0, name));
    _notice(_t('تم تسجيل تشغيل تجريبي فقط — لم يتم تنفيذ AI فعلي', 'Demo run recorded only — no AI task was executed'));
  }

  void _handleAgentAction(_WorkspaceEntry entry) {
    if (entry.value == _t('موافقة مطلوبة', 'Approval required')) {
      setState(() => _approvalRequests.add(entry.title));
      _notice(_t('تم تسجيل طلب موافقة Owner محليًا في المعاينة.', 'Owner approval request recorded locally in preview.'));
      return;
    }
    _runAgent(entry.title);
  }

  Widget _banner() {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.primaryContainer.withOpacity(.42),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(_t(
            'وضع واجهة تجريبية: التغييرات محلية ومؤقتة، ولا يتم حفظها في قاعدة البيانات.',
            'Frontend preview mode: changes are local and temporary; nothing is saved to the database.',
          ), style: Theme.of(context).textTheme.bodySmall)),
        ]),
      ),
    );
  }

  Widget _metricGrid() {
    final labels = switch (widget.module) {
      WorkspaceModule.finance => [(_t('الإيرادات', 'Revenue'), '248,500', Icons.trending_up), (_t('المصروفات', 'Expenses'), '83,200', Icons.trending_down), (_t('صافي التشغيل', 'Operating net'), '165,300', Icons.account_balance), (_t('فواتير معلقة', 'Pending invoices'), '12', Icons.receipt_long)],
      WorkspaceModule.people => [(_t('الموظفون', 'Employees'), '24', Icons.groups), (_t('حضور اليوم', 'Present today'), '21', Icons.how_to_reg), (_t('طلبات إجازة', 'Leave requests'), '3', Icons.event_busy), (_t('الرواتب', 'Payroll'), '156,000', Icons.payments)],
      WorkspaceModule.chat => [(_t('محادثات نشطة', 'Active chats'), '8', Icons.forum), (_t('غير مقروءة', 'Unread'), '3', Icons.mark_chat_unread), (_t('مجموعات الفريق', 'Team groups'), '4', Icons.groups), (_t('ملفات مشتركة', 'Shared files'), '16', Icons.attach_file)],
      WorkspaceModule.agents => [(_t('مساعدون جاهزون', 'Available agents'), '4', Icons.smart_toy), (_t('عمليات اليوم', "Today's runs"), '18', Icons.play_circle), (_t('بانتظار الموافقة', 'Awaiting approval'), '2', Icons.pending_actions), (_t('معدل النجاح', 'Success rate'), '94%', Icons.verified)],
    };
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 850 ? 4 : constraints.maxWidth >= 520 ? 4 : 2;
      final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final metric in labels)
          SizedBox(width: width, child: Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(metric.$3, color: Theme.of(context).colorScheme.primary, size: 20),
              const SizedBox(height: 8),
              Text(metric.$2, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text(metric.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ))),
      ]);
    });
  }

  Widget _entryList({bool agentActions = false}) {
    final entries = _visibleEntries;
    if (entries.isEmpty) return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(child: Text(_t('لا توجد نتائج مطابقة', 'No matching results'))),
    );
    return Column(children: [
      for (final entry in entries)
        Card(child: ListTile(
          leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primaryContainer, child: Icon(entry.icon, color: Theme.of(context).colorScheme.primary)),
          title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(entry.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: widget.module == WorkspaceModule.chat
              ? () => setState(() {
                  _selectedConversation = entry.title;
                  _readConversations.add(entry.title);
                })
              : () => _showEntryDetails(entry),
          trailing: widget.module == WorkspaceModule.chat
              ? Icon(
                  _readConversations.contains(entry.title)
                      ? Icons.drafts_outlined
                      : Icons.mark_chat_unread_outlined,
                  semanticLabel: _readConversations.contains(entry.title)
                      ? _t('مقروءة', 'Read')
                      : _t('غير مقروءة', 'Unread'),
                  color: Theme.of(context).colorScheme.primary,
                )
              : agentActions
              ? TextButton(
                  onPressed: () => _handleAgentAction(entry),
                  child: Text(entry.value == _t('موافقة مطلوبة', 'Approval required')
                      ? _t('طلب موافقة', 'Request approval')
                      : _t('تشغيل تجريبي', 'Test run')),
                )
              : ConstrainedBox(constraints: const BoxConstraints(maxWidth: 112), child: Text(entry.value, textAlign: TextAlign.end, style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700))),
        )),
    ]);
  }

  Widget _searchBox() => TextField(
    controller: _searchController,
    onChanged: (value) => setState(() => _search = value),
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search),
      hintText: _t('ابحث في القائمة...', 'Search this list...'),
      suffixIcon: _search.isEmpty ? null : IconButton(onPressed: () { _searchController.clear(); setState(() => _search = ''); }, icon: const Icon(Icons.close)),
      border: const OutlineInputBorder(),
      isDense: true,
    ),
  );

  Widget _financeTab(int index) {
    if (index == 2) {
      final invoices = [
        (_WorkspaceEntry(_t('فاتورة تصميم موقع', 'Website design invoice'), _t('العميل: شركة تجريبية • مستحقة خلال 5 أيام', 'Client: Sample company • Due in 5 days'), '12,500 EGP • ${_t('معلقة', 'Pending')}', Icons.pending_actions_outlined), 'Pending'),
        (_WorkspaceEntry(_t('فاتورة تطوير متجر', 'Store development invoice'), _t('العميل: متجر تجريبي • تم السداد', 'Client: Demo store • Paid'), '18,000 EGP • ${_t('مدفوعة', 'Paid')}', Icons.check_circle_outline), 'Paid'),
        (_WorkspaceEntry(_t('فاتورة صيانة شهرية', 'Monthly maintenance invoice'), _t('العميل: عميل تجريبي • متأخرة', 'Client: Sample client • Overdue'), '3,500 EGP • ${_t('متأخرة', 'Overdue')}', Icons.warning_amber_outlined), 'Overdue'),
      ];
      final filteredInvoices = invoices.where((item) => _invoiceFilter == 'All' || item.$2 == _invoiceFilter).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_t('الفواتير', 'Invoices'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final filter in ['All', 'Pending', 'Paid', 'Overdue'])
            ChoiceChip(
              label: Text(switch (filter) { 'All' => _t('الكل', 'All'), 'Pending' => _t('معلقة', 'Pending'), 'Paid' => _t('مدفوعة', 'Paid'), _ => _t('متأخرة', 'Overdue') }),
              selected: _invoiceFilter == filter,
              onSelected: (_) => setState(() => _invoiceFilter = filter),
            ),
        ]),
        const SizedBox(height: 8),
        if (filteredInvoices.isEmpty)
          Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(_t('لا توجد فواتير بهذه الحالة', 'No invoices with this status')))),
        for (final item in filteredInvoices)
          Card(child: ListTile(
            leading: Icon(item.$1.icon, color: Theme.of(context).colorScheme.primary),
            title: Text(item.$1.title),
            subtitle: Text(item.$1.subtitle),
            trailing: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 135), child: Text(item.$1.value, textAlign: TextAlign.end, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700))),
            onTap: () => _showEntryDetails(item.$1),
          )),
        Text(_t('حالات الفواتير توضيحية. إصدار الفواتير وتسجيل المدفوعات يتطلبان Backend.', 'Invoice statuses are illustrative. Issuing invoices and recording payments require a backend.'), style: Theme.of(context).textTheme.bodySmall),
      ]);
    }
    if (index == 0) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _metricGrid(),
      const SizedBox(height: 16),
      Text(_t('ملخص التدفق المالي', 'Cash flow snapshot'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        _progressRow(_t('الإيرادات', 'Revenue'), .74),
        const SizedBox(height: 16),
        _progressRow(_t('المصروفات', 'Expenses'), .32),
        const SizedBox(height: 12),
        Text(_t('النسب توضيحية فقط وليست أرقامًا محاسبية معتمدة.', 'Illustrative ratios, not verified accounting figures.'), style: Theme.of(context).textTheme.bodySmall),
      ]))),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _searchBox(),
      const SizedBox(height: 12),
      _entryList(),
    ]);
  }

  Widget _progressRow(String label, double value) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Row(children: [Expanded(child: Text(label)), Text('${(value * 100).round()}%')]),
    const SizedBox(height: 7),
    LinearProgressIndicator(value: value, minHeight: 8),
  ]);

  Widget _peopleTab(int index) {
    if (index == 0) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _metricGrid(),
      const SizedBox(height: 12),
      _searchBox(),
      const SizedBox(height: 8),
      _entryList(),
    ]);
    final isAttendance = index == 1;
    final isLeave = index == 2;
    final records = isAttendance
        ? <(String, String, int)>[
            (_t('21 موظفًا — حضور مسجل', '21 employees — attendance recorded'), 'Present', 0),
            (_t('موظفان — تأخير', '2 employees — late'), 'Late', 1),
            (_t('موظف واحد — غياب', '1 employee — absent'), 'Absent', 2),
          ]
        : isLeave
            ? <(String, String, int)>[
                (_t('طلب إجازة — أحمد محمد — قيد المراجعة', 'Leave request — Ahmed Mohamed — Pending review'), 'Pending', 0),
                (_t('طلب إجازة — سارة علي — موافق عليه', 'Leave request — Sara Ali — Approved'), 'Approved', 1),
              ]
            : <(String, String, int)>[
                (_t('إجمالي الرواتب التوضيحي: 156,000 EGP', 'Illustrative payroll total: 156,000 EGP'), 'Payroll', 0),
                (_t('موعد تجهيز الرواتب: نهاية الشهر', 'Payroll preparation: end of month'), 'Payroll', 1),
              ];
    final filteredRecords = records.where((record) => _hrFilter == 'All' || record.$2 == _hrFilter).toList();
    final filters = isAttendance
        ? ['All', 'Present', 'Late', 'Absent']
        : isLeave ? ['All', 'Pending', 'Approved'] : <String>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _metricGrid(),
      if (filters.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final filter in filters)
            ChoiceChip(
              label: Text(switch (filter) {
                'All' => _t('الكل', 'All'),
                'Present' => _t('حضور', 'Present'),
                'Late' => _t('تأخير', 'Late'),
                'Absent' => _t('غياب', 'Absent'),
                'Pending' => _t('قيد المراجعة', 'Pending'),
                _ => _t('موافق عليه', 'Approved'),
              }),
              selected: _hrFilter == filter,
              onSelected: (_) => setState(() => _hrFilter = filter),
            ),
        ]),
      ],
      const SizedBox(height: 12),
      if (filteredRecords.isEmpty)
        Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(_t('لا توجد سجلات بهذه الحالة', 'No records with this status')))),
      for (final record in filteredRecords)
        Card(child: ListTile(
          leading: Icon(isAttendance ? Icons.how_to_reg_outlined : isLeave ? Icons.event_note_outlined : Icons.payments_outlined),
          title: Text(record.$1),
          subtitle: isLeave && _approvedLeaveRequests.contains(record.$3)
              ? Text(_t('تمت الموافقة محليًا في المعاينة', 'Approved locally in preview'))
              : null,
          trailing: isLeave
              ? record.$2 == 'Pending'
                  ? TextButton(
                      onPressed: () => setState(() => _approvedLeaveRequests.add(record.$3)),
                      child: Text(_approvedLeaveRequests.contains(record.$3) ? _t('تمت الموافقة', 'Approved') : _t('موافقة تجريبية', 'Demo approve')),
                    )
                  : const Icon(Icons.check_circle_outline)
              : const Icon(Icons.chevron_right),
        )),
      Text(_t('بيانات الموارد البشرية هنا تجريبية. ربط الحضور والرواتب والإجازات يحتاج خدمات Backend وسياسات صلاحيات.', 'HR records are sample-only. Attendance, payroll, and leave workflows require backend services and permission policies.'), style: Theme.of(context).textTheme.bodySmall),
    ]);
  }

  Widget _chatTab(int index) {
    if (index == 1) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _metricGrid(),
      const SizedBox(height: 12),
      _entryList(),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _metricGrid(),
      const SizedBox(height: 12),
      _searchBox(),
      const SizedBox(height: 8),
      _entryList(),
      const SizedBox(height: 12),
      Text(_selectedConversation ?? _t('معاينة محادثة فريق CODEX', 'CODEX Team conversation preview'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Align(alignment: AlignmentDirectional.centerStart, child: _bubble(_t('صباح الخير، تم تحديث واجهة العملاء.', 'Good morning, the clients interface was updated.'))),
        const SizedBox(height: 8),
        Align(alignment: AlignmentDirectional.centerEnd, child: _bubble(_t('ممتاز، سأراجع التعديلات اليوم.', 'Great, I will review the changes today.'))),
        for (final message in (_conversationMessages[_selectedConversation ?? _t('فريق CODEX', 'CODEX Team')] ?? const <String>[])) ...[
          const SizedBox(height: 8),
          Align(alignment: AlignmentDirectional.centerEnd, child: _bubble(message)),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: _messageController, onSubmitted: (_) => _sendMessage(), decoration: InputDecoration(isDense: true, hintText: _t('اكتب رسالة تجريبية...', 'Write a demo message...'), border: const OutlineInputBorder()))),
          const SizedBox(width: 8),
          IconButton.filled(onPressed: _sendMessage, icon: const Icon(Icons.send)),
        ]),
        const SizedBox(height: 6),
        Text(_t('الرسائل لا تُرسل لأي مستخدم؛ تُعرض داخل هذه الجلسة فقط.', 'Messages are not delivered to users; they appear in this session only.'), style: Theme.of(context).textTheme.bodySmall),
      ]))),
    ]);
  }

  Widget _bubble(String text) => Container(
    constraints: const BoxConstraints(maxWidth: 300),
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
    child: Text(text),
  );

  Widget _agentsTab(int index) {
    if (index == 1) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _metricGrid(),
      const SizedBox(height: 12),
      for (final run in _sessionRuns) Card(child: ListTile(leading: const Icon(Icons.play_circle_outline), title: Text(run), subtitle: Text(_t('تشغيل تجريبي محلي', 'Local demo run')))),
      Card(child: ListTile(leading: const Icon(Icons.check_circle_outline), title: Text(_t('مساعد التقارير', 'Reports assistant')), subtitle: Text(_t('تم إنشاء ملخص أداء توضيحي', 'Illustrative performance summary generated')))),
      Card(child: ListTile(leading: const Icon(Icons.pending_outlined), title: Text(_t('مساعد المهام', 'Tasks assistant')), subtitle: Text(_t('ينتظر موافقة Owner في التصميم المستهدف', 'Owner approval required in the target workflow')))),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _metricGrid(),
      const SizedBox(height: 12),
      Text(_t('المساعدون المتاحون', 'Available agents'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      _entryList(agentActions: true),
      if (_approvalRequests.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(_t('طلبات موافقة Owner', 'Owner approval requests'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        for (final name in _approvalRequests)
          Card(child: ListTile(leading: const Icon(Icons.pending_actions_outlined), title: Text(name), subtitle: Text(_t('طلب محلي — ينتظر مراجعة Owner', 'Local request — awaiting Owner review')))),
      ],
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(_t(
        'التشغيل هنا تجريبي فقط. أي تنفيذ فعلي يحتاج ربط نموذج AI وأدواته وصلاحياته وسجل تدقيق وموافقات Owner.',
        'Runs are demo-only. Real execution requires an AI model, tools, permissions, audit logging, and Owner approvals.',
      ), style: Theme.of(context).textTheme.bodySmall))),
    ]);
  }

  Widget _tabContent(int index) => switch (widget.module) {
    WorkspaceModule.finance => _financeTab(index),
    WorkspaceModule.people => _peopleTab(index),
    WorkspaceModule.chat => _chatTab(index),
    WorkspaceModule.agents => _agentsTab(index),
  };

  @override
  Widget build(BuildContext context) {
    if (widget.module == WorkspaceModule.people) return const HrModulePage();
    final tabs = _tabs;
    return DefaultTabController(
      length: tabs.length,
      child: Directionality(
        textDirection: _ar ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_title),
            actions: [IconButton(tooltip: _t('معلومات الوحدة', 'Module information'), onPressed: () => showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(_title),
                content: Text(_t('هذه واجهة Frontend تجريبية. لا توجد عمليات محفوظة أو اتصالات Backend مفعلة لهذه الوحدة حتى الآن.', 'This is a frontend preview. Persistent operations and backend connections are not enabled for this module yet.')),
                actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(_t('إغلاق', 'Close')))],
              ),
            ), icon: const Icon(Icons.info_outline))],
            bottom: TabBar(
              isScrollable: true,
              onTap: (_) => setState(() {
                _hrFilter = 'All';
                _invoiceFilter = 'All';
              }),
              tabs: [for (final tab in tabs) Tab(text: tab)],
            ),
          ),
          body: LayoutBuilder(builder: (context, constraints) {
            final maxWidth = constraints.maxWidth >= 1200 ? 1120.0 : constraints.maxWidth;
            return Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: maxWidth,
                child: Column(children: [
                  Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), child: _banner()),
                  Expanded(child: TabBarView(children: [
                    for (var i = 0; i < tabs.length; i++)
                      ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 24), children: [
                        if (i == 0) ...[
                          const SizedBox(height: 4),
                          SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: _addEntry, icon: const Icon(Icons.add), label: Text(_primaryAction))),
                          const SizedBox(height: 12),
                        ],
                        _tabContent(i),
                        const SizedBox(height: 12),
                      ]),
                  ])),
                ]),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _WorkspaceEntry {
  const _WorkspaceEntry(this.title, this.subtitle, this.value, this.icon);
  final String title;
  final String subtitle;
  final String value;
  final IconData icon;
}
