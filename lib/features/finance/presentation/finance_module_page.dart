import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../domain/finance_record.dart';
import '../providers/finance_providers.dart';
import '../../users/data/user_management_repository.dart';

class FinanceModulePage extends ConsumerStatefulWidget {
  const FinanceModulePage({super.key});
  @override
  ConsumerState<FinanceModulePage> createState() => _FinanceModulePageState();
}

class _FinanceModulePageState extends ConsumerState<FinanceModulePage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<FinanceAccount> _accounts = const [];
  List<FinanceLedgerEntry> _ledger = const [];
  List<FinanceTransaction> _transactionRecords = const [];
  List<FinanceInvoice> _invoices = const [];
  List<FinanceCategory> _categories = const [];
  List<ManagedUser> _eligibleUsers = const [];
  AccessPolicy? _policy;
  DateTime? _fromDate;
  DateTime? _toDate;
  bool _loading = true;
  bool _saving = false;
  Object? _error;

  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  String _t(String ar, String en) => _ar ? ar : en;
  @override
  void initState() { super.initState(); _tabs = TabController(length: 4, vsync: this); _reload(); }
  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _reload() async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null) { if (mounted) setState(() { _loading = false; _error = StateError('Supabase unavailable'); }); return; }
    setState(() { _loading = true; _error = null; });
    try {
      final policy = await ref.read(accessPolicyProvider.future);
      final results = await Future.wait<Object>([
        repo.getAssignedAccounts(),
        repo.getLedgerEntries(from: _fromDate, to: _toDate?.add(const Duration(days: 1))),
        repo.getInvoices(from: _fromDate, to: _toDate),
        repo.getActiveCategories(),
        repo.getTransactions(from: _fromDate, to: _toDate?.add(const Duration(days: 1))),
      ]);
      var eligibleUsers = <ManagedUser>[];
      final client = ref.read(supabaseClientProvider);
      if (policy.role == CodexRole.owner && client != null) {
        try {
          eligibleUsers = (await UserManagementRepository(client).listUsers())
              .where((user) => user.isActive && (user.role == 'owner' || user.role == 'admin'))
              .toList(growable: false);
        } catch (_) {
          // Account assignment is disabled if the active-user directory is unavailable.
        }
      }
      if (!mounted) return;
      setState(() {
        _accounts = results[0] as List<FinanceAccount>;
        _ledger = results[1] as List<FinanceLedgerEntry>;
        _invoices = results[2] as List<FinanceInvoice>;
        _categories = results[3] as List<FinanceCategory>;
        _transactionRecords = results[4] as List<FinanceTransaction>;
        _eligibleUsers = eligibleUsers;
        _policy = policy;
        _loading = false;
      });
    } catch (error) { if (mounted) setState(() { _error = error; _loading = false; }); }
  }

  Future<void> _chooseDateRange() async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _fromDate != null && _toDate != null
          ? DateTimeRange(start: _fromDate!, end: _toDate!)
          : DateTimeRange(start: now.subtract(const Duration(days: 29)), end: now),
      helpText: _t('تصفية الحركات والفواتير بالتاريخ', 'Filter transactions and invoices by date'),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _fromDate = DateTime(selected.start.year, selected.start.month, selected.start.day);
      _toDate = DateTime(selected.end.year, selected.end.month, selected.end.day);
    });
    await _reload();
  }

  Future<void> _clearDateRange() async {
    setState(() { _fromDate = null; _toDate = null; });
    await _reload();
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

  Future<void> _editTransaction(FinanceTransaction transaction) async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null || _policy?.allows(CodexPermission.updateAssignedFinance) != true) return;
    if (_accounts.isEmpty) { _notice(_t('لا توجد حسابات نشطة.', 'No active accounts.')); return; }
    final amount = TextEditingController(text: transaction.amount);
    final description = TextEditingController(text: transaction.description ?? '');
    var kind = transaction.kind;
    var accountId = transaction.accountId;
    var categoryId = transaction.categoryId;
    var transferToAccountId = transaction.transferToAccountId;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(_t('تعديل الحركة المالية', 'Edit transaction')),
      content: SizedBox(width: 440, child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<FinanceTransactionKind>(
          initialValue: kind, decoration: InputDecoration(labelText: _t('نوع الحركة', 'Type')),
          items: FinanceTransactionKind.values.map((v) => DropdownMenuItem(value: v, child: Text(_kind(v)))).toList(),
          onChanged: (v) { if (v != null) update(() { kind = v; categoryId = null; final source = _accounts.firstWhere((a) => a.id == accountId); final targets = _accounts.where((a) => a.id != accountId && a.currencyCode == source.currencyCode && a.assignedToUid == source.assignedToUid); transferToAccountId = targets.isEmpty ? null : targets.first.id; }); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: accountId, decoration: InputDecoration(labelText: _t('الحساب', 'Account')),
          items: [
            if (!_accounts.any((a) => a.id == accountId)) DropdownMenuItem(value: accountId, enabled: false, child: Text(_t('الحساب الحالي مؤرشف', 'Current account archived'))),
            ..._accounts.map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} • ${a.currencyCode}'))),
          ],
          onChanged: (v) { if (v != null) update(() { accountId = v; final source = _accounts.firstWhere((a) => a.id == accountId); final targets = _accounts.where((a) => a.id != accountId && a.currencyCode == source.currencyCode && a.assignedToUid == source.assignedToUid); transferToAccountId = targets.isEmpty ? null : targets.first.id; }); },
        ),
        if (kind != FinanceTransactionKind.transfer) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String?>(
            initialValue: categoryId,
            decoration: InputDecoration(labelText: _t('التصنيف (اختياري)', 'Category (optional)')),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(_t('بدون تصنيف', 'No category'))),
              if (categoryId != null && !_categories.any((v) => v.id == categoryId)) DropdownMenuItem<String?>(value: categoryId, enabled: false, child: Text(_t('التصنيف الحالي مؤرشف', 'Current category archived'))),
              ..._categories.where((v) => v.kind == kind).map((v) => DropdownMenuItem<String?>(value: v.id, child: Text(v.name))),
            ],
            onChanged: (v) => update(() => categoryId = v),
          ),
        ],
        if (kind == FinanceTransactionKind.transfer) ...[
          const SizedBox(height: 10),
          Builder(builder: (context) {
            final source = _accounts.firstWhere((a) => a.id == accountId);
            final targets = _accounts.where((a) => a.id != accountId && a.currencyCode == source.currencyCode && a.assignedToUid == source.assignedToUid).toList();
            if (targets.isEmpty) return Text(_t('لا يوجد حساب وجهة متوافق.', 'No compatible destination account.'));
            if (!targets.any((a) => a.id == transferToAccountId)) transferToAccountId = targets.first.id;
            return DropdownButtonFormField<String>(
              initialValue: transferToAccountId,
              decoration: InputDecoration(labelText: _t('الحساب المستلم', 'Destination account')),
              items: targets.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
              onChanged: (v) { if (v != null) update(() => transferToAccountId = v); },
            );
          }),
        ],
        const SizedBox(height: 10),
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _t('المبلغ', 'Amount'))),
        const SizedBox(height: 10),
        TextField(controller: description, decoration: InputDecoration(labelText: _t('الوصف', 'Description'))),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('حفظ', 'Save'))),
      ],
    )));
    if (accepted != true) { amount.dispose(); description.dispose(); return; }
    final source = _accounts.firstWhere((a) => a.id == accountId);
    if (!isPositiveFinanceDecimal(amount.text.trim()) || !_accounts.any((a) => a.id == accountId && a.isActive) || (kind == FinanceTransactionKind.transfer && !_accounts.any((a) => a.id == transferToAccountId && a.id != accountId && a.currencyCode == source.currencyCode && a.assignedToUid == source.assignedToUid))) {
      _notice(_t('راجع المبلغ وحساب الوجهة.', 'Check the amount and destination account.'));
      amount.dispose(); description.dispose(); return;
    }
    setState(() => _saving = true);
    try {
      await repo.updateAssignedTransaction(UpdateFinanceTransaction(
        id: transaction.id, kind: kind, amount: amount.text.trim(), currencyCode: source.currencyCode,
        effectiveAt: transaction.effectiveAt, accountId: source.id,
        categoryId: kind == FinanceTransactionKind.transfer ? null : categoryId,
        transferToAccountId: kind == FinanceTransactionKind.transfer ? transferToAccountId : null,
        description: description.text.trim().isEmpty ? null : description.text.trim(),
      ));
      await _reload();
      _notice(_t('تم تحديث الحركة.', 'Transaction updated.'));
    } catch (_) { _notice(_t('تعذر تحديث الحركة. راجع الصلاحيات وقيود الحساب.', 'Could not update transaction. Check permissions and account constraints.')); }
    finally { amount.dispose(); description.dispose(); if (mounted) setState(() => _saving = false); }
  }

  Future<void> _archiveTransaction(FinanceTransaction transaction) async {
    final confirmed = await _confirmArchive(_t('أرشفة الحركة المالية؟', 'Archive transaction?'));
    if (!confirmed) return;
    await _runInvoiceAction(() => ref.read(financeRepositoryProvider)!.archiveAssignedTransaction(transaction.id), _t('تمت أرشفة الحركة.', 'Transaction archived.'));
  }

  Widget _transactionList() => _transactionRecords.isEmpty
      ? _empty(_t('لا توجد حركات مالية مسجلة.', 'No transactions recorded.'))
      : ListView(padding: const EdgeInsets.all(16), children: [
          for (final transaction in _transactionRecords) Card(child: ListTile(
            leading: Icon(transaction.kind == FinanceTransactionKind.income ? Icons.trending_up : transaction.kind == FinanceTransactionKind.expense ? Icons.trending_down : Icons.swap_horiz),
            title: Text(transaction.description?.isNotEmpty == true ? transaction.description! : _kind(transaction.kind)),
            subtitle: Text('${transaction.effectiveAt.toLocal()} • ${_accounts.where((a) => a.id == transaction.accountId).map((a) => a.name).firstOrNull ?? ''}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_money(transaction.amount, transaction.currencyCode), style: const TextStyle(fontWeight: FontWeight.w700)),
              PopupMenuButton<String>(
                onSelected: (value) { if (value == 'edit') _editTransaction(transaction); if (value == 'archive') _archiveTransaction(transaction); },
                itemBuilder: (_) => [
                  if (_policy?.allows(CodexPermission.updateAssignedFinance) == true) PopupMenuItem(value: 'edit', child: Text(_t('تعديل', 'Edit'))),
                  if (_policy?.allows(CodexPermission.archiveAssignedFinance) == true) PopupMenuItem(value: 'archive', child: Text(_t('أرشفة', 'Archive'))),
                ],
              ),
            ]),
          )),
        ]);

  Future<void> _manageAccount({FinanceAccount? account}) async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null || _policy?.allows(CodexPermission.manageFinanceAccounts) != true) return;
    if (_eligibleUsers.isEmpty) {
      _notice(_t('تعذر تحميل قائمة المالكين والمسؤولين النشطين.', 'Could not load active Owners and Admins.'));
      return;
    }
    final assignmentOptions = _eligibleUsers.toList();
    if (account != null && !assignmentOptions.any((u) => u.uid == account.assignedToUid)) {
      assignmentOptions.add(ManagedUser(uid: account.assignedToUid, fullName: _t('المسؤول الحالي غير نشط', 'Current assignee inactive'), role: 'inactive', isActive: false));
    }
    final name = TextEditingController(text: account?.name ?? '');
    var kind = account?.kind ?? FinanceAccountKind.cash;
    var currency = account?.currencyCode ?? 'EGP';
    var assigned = account?.assignedToUid ?? _eligibleUsers.first.uid;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(account == null ? _t('إضافة حساب مالي', 'Add finance account') : _t('تعديل الحساب', 'Edit account')),
      content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: InputDecoration(labelText: _t('اسم الحساب', 'Account name'))),
        const SizedBox(height: 10),
        DropdownButtonFormField<FinanceAccountKind>(
          initialValue: kind, decoration: InputDecoration(labelText: _t('النوع', 'Type')),
          items: FinanceAccountKind.values.map((v) => DropdownMenuItem(value: v, child: Text(switch(v) {
            FinanceAccountKind.cash => _t('نقدي', 'Cash'),
            FinanceAccountKind.bank => _t('بنكي', 'Bank'),
            FinanceAccountKind.wallet => _t('محفظة', 'Wallet'),
          }))).toList(),
          onChanged: (v) { if (v != null) update(() => kind = v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: currency, decoration: InputDecoration(labelText: _t('العملة (ISO)', 'Currency (ISO)')),
          items: ['EGP', 'USD', 'EUR', 'SAR', 'AED', 'GBP'].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) { if (v != null) update(() => currency = v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: assigned, decoration: InputDecoration(labelText: _t('المسؤول عن الحساب', 'Assigned Owner/Admin')),
          items: assignmentOptions.map((u) => DropdownMenuItem(value: u.uid, enabled: u.isActive, child: Text('${u.fullName} • ${u.role}'))).toList(),
          onChanged: (v) { if (v != null) update(() => assigned = v); },
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('حفظ', 'Save'))),
      ],
    )));
    if (accepted != true) { name.dispose(); return; }
    if (name.text.trim().isEmpty || !isFinanceCurrencyCode(currency) || !assignmentOptions.any((u) => u.uid == assigned && u.isActive)) {
      _notice(_t('أدخل اسمًا صحيحًا ورمز عملة صالحًا واختر مسؤولًا نشطًا.', 'Enter a valid name and currency, and choose an active assignee.'));
      name.dispose(); return;
    }
    setState(() => _saving = true);
    try {
      await repo.saveAccount(accountId: account?.id, name: name.text.trim(), kind: kind, currencyCode: currency, assignedToUid: assigned);
      await _reload();
      _notice(_t('تم حفظ الحساب.', 'Account saved.'));
    } catch (_) { _notice(_t('تعذر حفظ الحساب. قد تكون هناك حركات مرتبطة تمنع تغيير العملة أو المسؤول.', 'Could not save account. Existing activity may prevent changing its currency or assignee.')); }
    finally { name.dispose(); if (mounted) setState(() => _saving = false); }
  }

  Future<void> _archiveAccount(FinanceAccount account) async {
    final confirmed = await _confirmArchive(_t('أرشفة الحساب؟', 'Archive account?'));
    if (!confirmed) return;
    await _runInvoiceAction(() => ref.read(financeRepositoryProvider)!.archiveAccount(account.id), _t('تمت أرشفة الحساب.', 'Account archived.'));
  }

  Future<void> _manageCategory({FinanceCategory? category}) async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null || _policy?.allows(CodexPermission.manageFinanceCategories) != true) return;
    final name = TextEditingController(text: category?.name ?? '');
    var kind = category?.kind ?? FinanceTransactionKind.expense;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(category == null ? _t('إضافة تصنيف', 'Add category') : _t('تعديل التصنيف', 'Edit category')),
      content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: InputDecoration(labelText: _t('اسم التصنيف', 'Category name'))),
        const SizedBox(height: 10),
        DropdownButtonFormField<FinanceTransactionKind>(
          initialValue: kind, decoration: InputDecoration(labelText: _t('نوع الحركة', 'Transaction type')),
          items: FinanceTransactionKind.values.where((v) => v != FinanceTransactionKind.transfer).map((v) => DropdownMenuItem(value: v, child: Text(_kind(v)))).toList(),
          onChanged: (v) { if (v != null) update(() => kind = v); },
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('حفظ', 'Save'))),
      ],
    )));
    if (accepted != true) { name.dispose(); return; }
    if (name.text.trim().isEmpty || kind == FinanceTransactionKind.transfer) {
      _notice(_t('أدخل اسم تصنيف صحيحًا واختر إيرادًا أو مصروفًا.', 'Enter a name and choose income or expense.'));
      name.dispose(); return;
    }
    setState(() => _saving = true);
    try {
      await repo.saveCategory(categoryId: category?.id, name: name.text.trim(), kind: kind);
      await _reload();
      _notice(_t('تم حفظ التصنيف.', 'Category saved.'));
    } catch (_) { _notice(_t('تعذر حفظ التصنيف. قد يكون مستخدمًا في حركات سابقة.', 'Could not save category. It may be used by historical transactions.')); }
    finally { name.dispose(); if (mounted) setState(() => _saving = false); }
  }

  Future<void> _archiveCategory(FinanceCategory category) async {
    final confirmed = await _confirmArchive(_t('أرشفة التصنيف؟', 'Archive category?'));
    if (!confirmed) return;
    await _runInvoiceAction(() => ref.read(financeRepositoryProvider)!.archiveCategory(category.id), _t('تمت أرشفة التصنيف.', 'Category archived.'));
  }

  Future<bool> _confirmArchive(String title) async => await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(_t('سيتم إخفاؤه عن الاستخدام الجديد مع الاحتفاظ بالسجلات التاريخية.', 'It will be hidden from new use while historical records are retained.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('رجوع', 'Back'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('أرشفة', 'Archive'))),
      ],
    ),
  ) ?? false;

  Widget _accountsAndCategories() {
    if (_policy?.role != CodexRole.owner) return _empty(_t('إدارة الحسابات والتصنيفات متاحة للمالك فقط.', 'Account and category management is Owner-only.'));
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Expanded(child: Text(_t('الحسابات المالية', 'Finance accounts'), style: Theme.of(context).textTheme.titleMedium)),
        TextButton.icon(onPressed: _saving ? null : () => _manageAccount(), icon: const Icon(Icons.add), label: Text(_t('إضافة', 'Add'))),
      ]),
      if (_accounts.isEmpty) _empty(_t('لا توجد حسابات نشطة.', 'No active accounts.')),
      for (final account in _accounts) Card(child: ListTile(
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(account.name),
        subtitle: Text('${account.kind.name} • ${account.currencyCode} • ${_eligibleUsers.where((u) => u.uid == account.assignedToUid).map((u) => u.fullName).firstOrNull ?? account.assignedToUid}'),
        trailing: PopupMenuButton<String>(
          onSelected: (value) { if (value == 'edit') _manageAccount(account: account); if (value == 'archive') _archiveAccount(account); },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(_t('تعديل', 'Edit'))),
            PopupMenuItem(value: 'archive', child: Text(_t('أرشفة', 'Archive'))),
          ],
        ),
      )),
      const Divider(height: 32),
      Row(children: [
        Expanded(child: Text(_t('التصنيفات', 'Categories'), style: Theme.of(context).textTheme.titleMedium)),
        TextButton.icon(onPressed: _saving ? null : () => _manageCategory(), icon: const Icon(Icons.add), label: Text(_t('إضافة', 'Add'))),
      ]),
      if (_categories.isEmpty) _empty(_t('لا توجد تصنيفات نشطة.', 'No active categories.')),
      for (final category in _categories) Card(child: ListTile(
        leading: Icon(category.kind == FinanceTransactionKind.income ? Icons.trending_up : Icons.trending_down),
        title: Text(category.name),
        subtitle: Text(_kind(category.kind)),
        trailing: PopupMenuButton<String>(
          onSelected: (value) { if (value == 'edit') _manageCategory(category: category); if (value == 'archive') _archiveCategory(category); },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(_t('تعديل', 'Edit'))),
            PopupMenuItem(value: 'archive', child: Text(_t('أرشفة', 'Archive'))),
          ],
        ),
      )),
    ]);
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

  Future<void> _editDraftInvoice(FinanceInvoice invoice, List<FinanceInvoiceItem> existingItems) async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null || _policy?.allows(CodexPermission.updateAssignedFinanceInvoices) != true) return;
    final descriptions = existingItems.map((e) => TextEditingController(text: e.description)).toList();
    final quantities = existingItems.map((e) => TextEditingController(text: e.quantity)).toList();
    final prices = existingItems.map((e) => TextEditingController(text: e.unitPrice)).toList();
    if (descriptions.isEmpty) {
      descriptions.add(TextEditingController()); quantities.add(TextEditingController(text: '1')); prices.add(TextEditingController());
    }
    var dueDate = invoice.dueDate;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(_t('تعديل مسودة الفاتورة', 'Edit invoice draft')),
      content: SizedBox(width: 520, height: 430, child: Column(children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_t('تاريخ الاستحقاق', 'Due date')),
          subtitle: Text(dueDate.toLocal().toString().split(' ').first),
          trailing: IconButton(icon: const Icon(Icons.calendar_month), onPressed: () async {
            final selected = await showDatePicker(context: dialogContext, initialDate: dueDate, firstDate: DateTime.now().subtract(const Duration(days: 3650)), lastDate: DateTime.now().add(const Duration(days: 3650)));
            if (selected != null) update(() => dueDate = selected);
          }),
        ),
        const Divider(),
        Expanded(child: ListView.builder(
          itemCount: descriptions.length,
          itemBuilder: (context, index) => Card(child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              Row(children: [
                Expanded(child: Text(_t('بند ${index + 1}', 'Item ${index + 1}'))),
                IconButton(onPressed: descriptions.length <= 1 ? null : () => update(() {
                  descriptions.removeAt(index).dispose(); quantities.removeAt(index).dispose(); prices.removeAt(index).dispose();
                }), icon: const Icon(Icons.delete_outline)),
              ]),
              TextField(controller: descriptions[index], decoration: InputDecoration(labelText: _t('الوصف', 'Description'))),
              Row(children: [
                Expanded(child: TextField(controller: quantities[index], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _t('الكمية', 'Quantity')))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: prices[index], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _t('سعر الوحدة', 'Unit price')))),
              ]),
            ]),
          )),
        )),
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(
          onPressed: () => update(() { descriptions.add(TextEditingController()); quantities.add(TextEditingController(text: '1')); prices.add(TextEditingController()); }),
          icon: const Icon(Icons.add), label: Text(_t('إضافة بند', 'Add item')),
        )),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('حفظ التعديلات', 'Save changes'))),
      ],
    )));
    if (accepted != true) {
      for (final controller in [...descriptions, ...quantities, ...prices]) { controller.dispose(); }
      return;
    }
    final today = DateTime.now();
    final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final todayDay = DateTime(today.year, today.month, today.day);
    final valid = !dueDay.isBefore(todayDay) && descriptions.isNotEmpty && List.generate(descriptions.length, (i) =>
      descriptions[i].text.trim().isNotEmpty &&
      isPositiveFinanceDecimal(quantities[i].text.trim()) &&
      isPositiveFinanceDecimal(prices[i].text.trim())).every((v) => v);
    if (!valid) {
      _notice(_t('راجع تاريخ الاستحقاق وأوصاف البنود والكميات والأسعار، ويجب وجود بند واحد على الأقل.', 'Check the due date, item descriptions, quantities and prices; at least one item is required.'));
      for (final controller in [...descriptions, ...quantities, ...prices]) { controller.dispose(); }
      return;
    }
    setState(() => _saving = true);
    try {
      await repo.updateDraftInvoice(
        invoiceId: invoice.id,
        dueDate: dueDate,
        currencyCode: invoice.currencyCode,
        clientId: invoice.clientId,
        items: List.generate(descriptions.length, (i) => FinanceInvoiceItemDraft(
          description: descriptions[i].text.trim(),
          quantity: quantities[i].text.trim(),
          unitPrice: prices[i].text.trim(),
        )),
      );
      await _reload();
      _notice(_t('تم تحديث مسودة الفاتورة.', 'Invoice draft updated.'));
    } catch (_) { _notice(_t('تعذر تحديث المسودة. تأكد أنها غير صادرة وأن لديك الصلاحية.', 'Could not update draft. Ensure it is not issued and you have permission.')); }
    finally {
      for (final controller in [...descriptions, ...quantities, ...prices]) { controller.dispose(); }
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _assignInvoice(FinanceInvoice invoice) async {
    final repo = ref.read(financeRepositoryProvider);
    if (repo == null || _policy?.allows(CodexPermission.assignFinanceInvoices) != true) return;
    if (_eligibleUsers.isEmpty) {
      _notice(_t('لا يوجد مالك أو مسؤول نشط متاح للتعيين.', 'No active Owner or Admin is available for assignment.'));
      return;
    }
    var selectedUid = _eligibleUsers.any((u) => u.uid == invoice.assignedToUid)
        ? invoice.assignedToUid
        : _eligibleUsers.first.uid;
    final accepted = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(_t('تعيين الفاتورة', 'Assign invoice')),
      content: SizedBox(width: 380, child: DropdownButtonFormField<String>(
        initialValue: selectedUid,
        decoration: InputDecoration(labelText: _t('المسؤول الجديد', 'New assignee')),
        items: _eligibleUsers.map((u) => DropdownMenuItem(value: u.uid, child: Text('${u.fullName} • ${u.role}'))).toList(),
        onChanged: (v) { if (v != null) update(() => selectedUid = v); },
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(_t('إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(_t('تأكيد التعيين', 'Confirm assignment'))),
      ],
    )));
    if (accepted != true || selectedUid == invoice.assignedToUid) return;
    await _runInvoiceAction(() => repo.assignInvoice(invoice.id, selectedUid), _t('تم تعيين الفاتورة.', 'Invoice reassigned.'));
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
          if (policy.allows(CodexPermission.assignFinanceInvoices))
            TextButton(onPressed: () { Navigator.pop(dialogContext); _assignInvoice(invoice); }, child: Text(_t('تغيير المسؤول', 'Reassign'))),
          if (invoice.status == FinanceInvoiceStatus.draft && policy.allows(CodexPermission.updateAssignedFinanceInvoices))
            TextButton(onPressed: () { Navigator.pop(dialogContext); _editDraftInvoice(invoice, items); }, child: Text(_t('تعديل المسودة', 'Edit draft'))),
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
  String _currencyNet(String currency) => sumFinanceDecimalStrings(
    _ledger.where((entry) => entry.currencyCode == currency).map((entry) => entry.signedAmount),
  );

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
      for (final currency in currencies) Card(child: ListTile(
        leading: const Icon(Icons.currency_exchange),
        title: Text(currency),
        subtitle: Text(_t(
          'صافي الحركة: ${_currencyNet(currency)} • عدد القيود: ${_ledger.where((e) => e.currencyCode == currency).length}',
          'Net movement: ${_currencyNet(currency)} • Ledger entries: ${_ledger.where((e) => e.currencyCode == currency).length}',
        )),
      )),
      const SizedBox(height: 16),
      Text(_t('أحدث الحركات', 'Recent transactions'), style: Theme.of(context).textTheme.titleMedium),
      for (final e in _ledger.take(5)) _ledgerTile(e),
    ]);
  }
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
            if (_fromDate != null && _toDate != null)
              IconButton(onPressed: _loading || _saving ? null : _clearDateRange, tooltip: _t('مسح التصفية', 'Clear date filter'), icon: const Icon(Icons.filter_alt_off)),
            IconButton(onPressed: _loading || _saving ? null : _chooseDateRange, tooltip: _t('تصفية بالتاريخ', 'Filter by date'), icon: const Icon(Icons.date_range)),
            IconButton(onPressed: _loading || _saving ? null : _reload, tooltip: _t('تحديث', 'Refresh'), icon: const Icon(Icons.refresh)),
          ],
          bottom: TabBar(controller: _tabs, isScrollable: true, onTap: (_) => setState(() {}), tabs: [
            Tab(text: _t('نظرة عامة', 'Overview')), Tab(text: _t('الحركات', 'Transactions')), Tab(text: _t('الفواتير', 'Invoices')), Tab(text: _t('الحسابات والتصنيفات', 'Accounts & Categories')),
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
          : TabBarView(controller: _tabs, children: [_overview(), _transactionList(), _invoiceList(), _accountsAndCategories()]),
        floatingActionButton: repo != null && !_loading && _error == null
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : () async {
                final policy = await ref.read(accessPolicyProvider.future);
                if (!mounted) return;
                if (_tabs.index == 3) { _notice(_t('استخدم أزرار إدارة الحسابات والتصنيفات.', 'Use the account and category management actions.')); } else if (_tabs.index == 2 && policy.allows(CodexPermission.createFinanceInvoices)) {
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
