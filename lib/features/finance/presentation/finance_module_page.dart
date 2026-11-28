import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../domain/finance_record.dart';
import '../providers/finance_providers.dart';

class FinanceModulePage extends ConsumerStatefulWidget {
  const FinanceModulePage({super.key});
  @override
  ConsumerState<FinanceModulePage> createState() => _FinanceModulePageState();
}

class _FinanceModulePageState extends ConsumerState<FinanceModulePage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<FinanceAccount> _accounts = const [];
  List<FinanceLedgerEntry> _ledger = const [];
  List<FinanceInvoice> _invoices = const [];
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String ar, String en) => _ar ? ar : en;
  @override
  void initState() { super.initState(); _tabs = TabController(length: 3, vsync: this); _reload(); }
  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _reload() async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null) { if (mounted) setState(() { _loading = false; _error = StateError('Supabase unavailable'); }); return; }
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait<Object>([repo.getAssignedAccounts(), repo.getLedgerEntries(), repo.getInvoices()]);
      if (!mounted) return;
      setState(() {
        _accounts = results[0] as List<FinanceAccount>;
        _ledger = results[1] as List<FinanceLedgerEntry>;
        _invoices = results[2] as List<FinanceInvoice>;
        _loading = false;
      });
    } catch (error) { if (mounted) setState(() { _error = error; _loading = false; }); }
  }

  String _kind(FinanceTransactionKind kind) => switch (kind) {
    FinanceTransactionKind.income => _t('إيراد', 'Income'),
    FinanceTransactionKind.expense => _t('مصروف', 'Expense'),
    FinanceTransactionKind.transfer => _t('تحويل', 'Transfer'),
  };
  String _status(FinanceInvoiceStatus status) => switch (status) {
    FinanceInvoiceStatus.draft => _t('مسودة', 'Draft'),
    FinanceInvoiceStatus.issued => _t('صادرة', 'Issued'),
    FinanceInvoiceStatus.partiallyPaid => _t('مدفوعة جزئيًا', 'Partially paid'),
    FinanceInvoiceStatus.paid => _t('مدفوعة', 'Paid'),
    FinanceInvoiceStatus.overdue => _t('متأخرة', 'Overdue'),
    FinanceInvoiceStatus.cancelled => _t('ملغاة', 'Cancelled'),
  };
  String _money(String amount, String currency) => '$amount $currency';

  Future<void> _createTransaction() async {
    if (_accounts.isEmpty) { _notice(_t('لا يوجد حساب مالي نشط متاح لك.', 'No active finance account is available.')); return; }
    final amount = TextEditingController();
    final description = TextEditingController();
    var kind = FinanceTransactionKind.expense;
    var accountId = _accounts.first.id;
    String? transferToAccountId;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(_t('إضافة حركة مالية', 'Add transaction')),
      content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<FinanceTransactionKind>(
          initialValue: kind, decoration: InputDecoration(labelText: _t('نوع الحركة', 'Type')),
          items: FinanceTransactionKind.values.map((v) => DropdownMenuItem(value: v, child: Text(_kind(v)))).toList(),
          onChanged: (v) { if (v != null) update(() { kind = v; final source = _accounts.firstWhere((a) => a.id == accountId); final destinations = _accounts.where((a) => a.id != accountId && a.currencyCode == source.currencyCode && a.assignedToUid == source.assignedToUid); transferToAccountId = destinations.isEmpty ? null : destinations.first.id; }); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: accountId, decoration: InputDecoration(labelText: _t('الحساب', 'Account')),
          items: _accounts.map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} (${a.currencyCode})'))).toList(),
          onChanged: (v) { if (v != null) update(() { accountId = v; final source = _accounts.firstWhere((a) => a.id == accountId); final destinations = _accounts.where((a) => a.id != accountId && a.currencyCode == source.currencyCode && a.assignedToUid == source.assignedToUid); transferToAccountId = destinations.isEmpty ? null : destinations.first.id; }); },
        ),
        if (kind == FinanceTransactionKind.transfer) ...[
          const SizedBox(height: 10),
          Builder(builder: (context) {
            final source = _accounts.firstWhere((a) => a.id == accountId);
            final destinations = _accounts.where((a) => a.id != accountId && a.currencyCode == source.currencyCode && a.assignedToUid == source.assignedToUid).toList();
            if (destinations.isEmpty) return Text(_t('لا يوجد حساب وجهة بنفس العملة ونفس المسؤول.', 'No destination account with matching currency and assignment.'));
            transferToAccountId ??= destinations.first.id;
            return DropdownButtonFormField<String>(
              initialValue: transferToAccountId,
              decoration: InputDecoration(labelText: _t('الحساب المستلم', 'Destination account')),
              items: destinations.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
              onChanged: (v) { if (v != null) transferToAccountId = v; },
            );
          }),
        ],
        const SizedBox(height: 10),
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _t('المبلغ', 'Amount'))),
        const SizedBox(height: 10),
        TextField(controller: description, decoration: InputDecoration(labelText: _t('الوصف (اختياري)', 'Description (optional)'))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('حفظ', 'Save'))),
      ],
    )));
    if (accepted != true) { amount.dispose(); description.dispose(); return; }
    final value = amount.text.trim();
    if (!isPositiveFinanceDecimal(value)) {
      _notice(_t('أدخل مبلغًا عشريًا صحيحًا أكبر من صفر.', 'Enter a valid positive decimal amount.'));
      amount.dispose(); description.dispose(); return;
    }
    final account = _accounts.firstWhere((a) => a.id == accountId);
    if (kind == FinanceTransactionKind.transfer && transferToAccountId == null) {
      _notice(_t('التحويل يحتاج حساب وجهة متوافقًا.', 'A transfer requires a compatible destination account.'));
      amount.dispose(); description.dispose(); return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(financeRepositoryProvider)!.createTransaction(CreateFinanceTransaction(
        kind: kind, amount: value, currencyCode: account.currencyCode, effectiveAt: DateTime.now(),
        accountId: account.id, transferToAccountId: kind == FinanceTransactionKind.transfer ? transferToAccountId : null,
        description: description.text.trim().isEmpty ? null : description.text.trim(),
      ));
      await _reload();
      _notice(_t('تم حفظ الحركة بنجاح.', 'Transaction saved.'));
    } catch (_) {
      _notice(_t('تعذر حفظ الحركة. راجع الصلاحيات والاتصال.', 'Could not save transaction. Check permissions and connection.'));
    } finally {
      amount.dispose(); description.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createInvoice() async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null) return;
    final description = TextEditingController();
    final quantity = TextEditingController(text: '1');
    final unitPrice = TextEditingController();
    final dueDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 14)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (dueDate == null || !mounted) {
      description.dispose(); quantity.dispose(); unitPrice.dispose(); return;
    }
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(_t('إنشاء مسودة فاتورة', 'Create invoice draft')),
      content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: description, decoration: InputDecoration(labelText: _t('وصف البند', 'Item description'))),
        const SizedBox(height: 10),
        TextField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _t('الكمية', 'Quantity'))),
        const SizedBox(height: 10),
        TextField(controller: unitPrice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _t('سعر الوحدة', 'Unit price'))),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: Text(_t('العملة: EGP • تاريخ الاستحقاق: ${dueDate.toLocal().toString().split(' ').first}', 'Currency: EGP • Due: ${dueDate.toLocal().toString().split(' ').first}'))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('إنشاء مسودة', 'Create draft'))),
      ],
    ));
    if (accepted != true) { description.dispose(); quantity.dispose(); unitPrice.dispose(); return; }
    final q = quantity.text.trim();
    final p = unitPrice.text.trim();
    if (description.text.trim().isEmpty || !isPositiveFinanceDecimal(q) || !isPositiveFinanceDecimal(p)) {
      _notice(_t('راجع وصف البند والكمية وسعر الوحدة.', 'Check item description, quantity and unit price.'));
      description.dispose(); quantity.dispose(); unitPrice.dispose(); return;
    }
    setState(() => _saving = true);
    try {
      await repo.createDraftInvoice(CreateFinanceInvoice(
        dueDate: dueDate,
        currencyCode: 'EGP',
        items: [FinanceInvoiceItemDraft(description: description.text.trim(), quantity: q, unitPrice: p)],
      ));
      await _reload();
      _notice(_t('تم إنشاء مسودة الفاتورة.', 'Invoice draft created.'));
    } catch (_) {
      _notice(_t('تعذر إنشاء الفاتورة. راجع الصلاحيات والاتصال.', 'Could not create invoice. Check permissions and connection.'));
    } finally {
      description.dispose(); quantity.dispose(); unitPrice.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _recordPayment(FinanceInvoice invoice) async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null) return;
    final amount = TextEditingController();
    final reference = TextEditingController();
    var method = FinancePaymentMethod.cash;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(_t('تسجيل دفعة', 'Record payment')),
      content: SizedBox(width: 400, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _t('المبلغ', 'Amount'))),
        const SizedBox(height: 10),
        DropdownButtonFormField<FinancePaymentMethod>(
          initialValue: method,
          decoration: InputDecoration(labelText: _t('طريقة الدفع', 'Payment method')),
          items: FinancePaymentMethod.values.map((v) => DropdownMenuItem(value: v, child: Text(switch(v) {
            FinancePaymentMethod.cash => _t('نقدي', 'Cash'),
            FinancePaymentMethod.bankTransfer => _t('تحويل بنكي', 'Bank transfer'),
            FinancePaymentMethod.card => _t('بطاقة', 'Card'),
            FinancePaymentMethod.wallet => _t('محفظة', 'Wallet'),
            FinancePaymentMethod.other => _t('أخرى', 'Other'),
          }))).toList(),
          onChanged: (v) { if (v != null) update(() => method = v); },
        ),
        const SizedBox(height: 10),
        TextField(controller: reference, decoration: InputDecoration(labelText: _t('مرجع العملية (اختياري)', 'Reference (optional)'))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('تسجيل', 'Record'))),
      ],
    )));
    if (accepted != true) { amount.dispose(); reference.dispose(); return; }
    if (!isPositiveFinanceDecimal(amount.text.trim())) {
      _notice(_t('أدخل مبلغًا صحيحًا أكبر من صفر.', 'Enter a valid amount greater than zero.'));
      amount.dispose(); reference.dispose(); return;
    }
    setState(() => _saving = true);
    try {
      await repo.recordInvoicePayment(RecordFinanceInvoicePayment(
        invoiceId: invoice.id, amount: amount.text.trim(), currencyCode: invoice.currencyCode,
        paidAt: DateTime.now(), method: method,
        reference: reference.text.trim().isEmpty ? null : reference.text.trim(),
      ));
      await _reload();
      _notice(_t('تم تسجيل الدفعة.', 'Payment recorded.'));
    } catch (_) {
      _notice(_t('تعذر تسجيل الدفعة. قد يكون المبلغ أكبر من المتبقي.', 'Could not record payment. The amount may exceed the outstanding balance.'));
    } finally {
      amount.dispose(); reference.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showInvoice(FinanceInvoice invoice) async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null) return;
    try {
      final values = await Future.wait<Object>([repo.getInvoiceItems(invoice.id), repo.getInvoicePayments(invoice.id)]);
      if (!mounted) return;
      final items = values[0] as List<FinanceInvoiceItem>;
      final payments = values[1] as List<FinancePayment>;
      final policy = await ref.read(accessPolicyProvider.future);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
        title: Text(invoice.invoiceNumber),
        content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(_t('العميل: ', 'Client: ') + (invoice.clientNameSnapshot ?? _t('غير محدد', 'Unspecified'))),
          Text(_t('الحالة: ', 'Status: ') + _status(invoice.status)),
          Text(_t('الإجمالي: ', 'Total: ') + _money(invoice.total, invoice.currencyCode)),
          Text(_t('المدفوع: ', 'Paid: ') + _money(invoice.paidTotal, invoice.currencyCode)),
          Text(_t('المتبقي: ', 'Outstanding: ') + _money(invoice.outstandingTotal ?? invoice.total, invoice.currencyCode)),
          const Divider(),
          Text(_t('بنود الفاتورة', 'Invoice items'), style: const TextStyle(fontWeight: FontWeight.bold)),
          for (final item in items) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(item.description), subtitle: Text('${item.quantity} × ${item.unitPrice}'), trailing: Text(item.lineTotal)),
          const Divider(),
          Text(_t('المدفوعات', 'Payments'), style: const TextStyle(fontWeight: FontWeight.bold)),
          if (payments.isEmpty) Text(_t('لا توجد مدفوعات.', 'No payments recorded.')),
          for (final payment in payments) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(_money(payment.amount, payment.currencyCode)), subtitle: Text(payment.paidAt.toLocal().toString())),
        ]))),
        actions: [
          if (invoice.status == FinanceInvoiceStatus.draft && policy.allows(CodexPermission.issueFinanceInvoices))
            TextButton(onPressed: () async {
              Navigator.pop(dialogContext);
              await _runInvoiceAction(() => repo.issueInvoice(invoice.id), _t('تم إصدار الفاتورة.', 'Invoice issued.'));
            }, child: Text(_t('إصدار الفاتورة', 'Issue invoice'))),
          if (!isPositiveFinanceDecimal(invoice.paidTotal) && invoice.status != FinanceInvoiceStatus.paid && invoice.status != FinanceInvoiceStatus.cancelled && policy.allows(CodexPermission.cancelFinanceInvoices))
            TextButton(onPressed: () async {
              Navigator.pop(dialogContext);
              await _runInvoiceAction(() => repo.cancelInvoice(invoice.id), _t('تم إلغاء الفاتورة.', 'Invoice cancelled.'));
            }, child: Text(_t('إلغاء الفاتورة', 'Cancel invoice'))),
          if ((invoice.status == FinanceInvoiceStatus.issued || invoice.status == FinanceInvoiceStatus.partiallyPaid || invoice.status == FinanceInvoiceStatus.overdue) && policy.allows(CodexPermission.recordFinancePayments))
            TextButton(onPressed: () { Navigator.pop(dialogContext); _recordPayment(invoice); }, child: Text(_t('تسجيل دفعة', 'Record payment'))),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(_t('إغلاق', 'Close'))),
        ],
      ));
    } catch (_) { _notice(_t('تعذر تحميل تفاصيل الفاتورة.', 'Could not load invoice details.')); }
  }

  Future<void> _runInvoiceAction(Future<void> Function() action, String success) async {
    setState(() => _saving = true);
    try { await action(); await _reload(); _notice(success); }
    catch (_) { _notice(_t('تعذر تنفيذ العملية. راجع الصلاحيات والاتصال.', 'Action failed. Check permissions and connection.')); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  void _notice(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }
  Widget _empty(String value) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(value, textAlign: TextAlign.center)));
  Widget _ledgerTile(FinanceLedgerEntry e) => Card(child: ListTile(
    leading: Icon(e.signedAmount.startsWith('-') ? Icons.south_west : Icons.north_east),
    title: Text(e.description?.isNotEmpty == true ? e.description! : _kind(e.kind)),
    subtitle: Text('${e.effectiveAt.toLocal()} • ${e.ledgerLeg}'),
    trailing: Text(_money(e.signedAmount, e.currencyCode), style: const TextStyle(fontWeight: FontWeight.w700)),
  ));
  Widget _metric(String label, String value, IconData icon) => SizedBox(width: 145, child: Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Icon(icon, color: CodexColors.primary), const SizedBox(height: 8), Text(value, style: Theme.of(context).textTheme.headlineSmall), Text(label, maxLines: 2),
  ]))));
  Widget _overview() {
    final currencies = _ledger.map((e) => e.currencyCode).toSet().toList()..sort();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _metric(_t('الحسابات النشطة', 'Active accounts'), '${_accounts.length}', Icons.account_balance_wallet_outlined),
        _metric(_t('الحركات', 'Ledger entries'), '${_ledger.length}', Icons.swap_vert),
        _metric(_t('الفواتير', 'Invoices'), '${_invoices.length}', Icons.receipt_long_outlined),
      ]),
      const SizedBox(height: 16),
      Text(_t('ملخص حسب العملة', 'Currency breakdown'), style: Theme.of(context).textTheme.titleMedium),
      if (currencies.isEmpty) _empty(_t('لا توجد حركات مالية بعد.', 'No financial activity yet.')),
      for (final currency in currencies) Card(child: ListTile(leading: const Icon(Icons.currency_exchange), title: Text(currency), subtitle: Text(_t(
        'عدد القيود: ${_ledger.where((e) => e.currencyCode == currency).length}',
        'Ledger entries: ${_ledger.where((e) => e.currencyCode == currency).length}',
      )))),
      const SizedBox(height: 16),
      Text(_t('أحدث الحركات', 'Recent transactions'), style: Theme.of(context).textTheme.titleMedium),
      for (final e in _ledger.take(5)) _ledgerTile(e),
    ]);
  }
  Widget _transactions() => _ledger.isEmpty ? _empty(_t('لا توجد حركات مالية مسجلة.', 'No transactions recorded.')) : ListView(padding: const EdgeInsets.all(16), children: [for (final e in _ledger) _ledgerTile(e)]);
  Widget _invoiceList() => _invoices.isEmpty ? _empty(_t('لا توجد فواتير متاحة.', 'No invoices available.')) : ListView(padding: const EdgeInsets.all(16), children: [
    for (final invoice in _invoices) Card(child: ListTile(
      leading: const Icon(Icons.receipt_long_outlined), title: Text(invoice.invoiceNumber),
      subtitle: Text('${invoice.clientNameSnapshot ?? _t('عميل غير محدد', 'Unspecified client')} • ${_status(invoice.status)}'),
      trailing: Text(_money(invoice.total, invoice.currencyCode), style: const TextStyle(fontWeight: FontWeight.w700)),
      onTap: () => _showInvoice(invoice),
    )),
  ]);

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(financeRepositoryProvider);
    final arabic = _ar;
    return Directionality(
      textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_t('الإدارة المالية', 'Finance')),
          actions: [
            IconButton(onPressed: _loading || _saving ? null : _reload, tooltip: _t('تحديث', 'Refresh'), icon: const Icon(Icons.refresh)),
          ],
          bottom: TabBar(controller: _tabs, isScrollable: true, onTap: (_) => setState(() {}), tabs: [
            Tab(text: _t('نظرة عامة', 'Overview')), Tab(text: _t('الحركات', 'Transactions')), Tab(text: _t('الفواتير', 'Invoices')),
          ]),
        ),
        body: repo == null
          ? _empty(_t('اتصال قاعدة البيانات غير مُهيأ. لم يتم عرض بيانات تجريبية.', 'Database connection is not configured. No sample data is shown.'))
          : _loading ? const Center(child: CircularProgressIndicator())
          : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off_outlined, size: 42),
              Text(_t('تعذر تحميل البيانات المالية.', 'Could not load Finance data.')),
              OutlinedButton.icon(onPressed: _reload, icon: const Icon(Icons.refresh), label: Text(_t('إعادة المحاولة', 'Retry'))),
            ])))
          : TabBarView(controller: _tabs, children: [_overview(), _transactions(), _invoiceList()]),
        floatingActionButton: repo != null && !_loading && _error == null
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : () async {
                final policy = await ref.read(accessPolicyProvider.future);
                if (!mounted) return;
                if (_tabs.index == 2 && policy.allows(CodexPermission.createFinanceInvoices)) {
                  await _createInvoice();
                } else if (_tabs.index != 2 && policy.allows(CodexPermission.createFinanceTransaction)) {
                  await _createTransaction();
                } else {
                  _notice(_t('ليس لديك صلاحية لهذه العملية.', 'You do not have permission for this action.'));
                }
              },
              icon: const Icon(Icons.add),
              label: Text(_tabs.index == 2 ? _t('فاتورة جديدة', 'New invoice') : _t('حركة جديدة', 'New transaction')),
            )
          : null,
      ),
    );
  }
}
