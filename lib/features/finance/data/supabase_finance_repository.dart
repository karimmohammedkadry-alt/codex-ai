import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/finance_record.dart';
import 'finance_repository.dart';

/// Supabase implementation for operational Finance.
///
/// Reads rely on Postgres RLS. Mutations call trusted RPCs; this class never
/// writes directly to Finance tables and never sends a caller-controlled actor
/// or assignment UID.
class SupabaseFinanceRepository implements FinanceRepository {
  SupabaseFinanceRepository(this._client);

  final SupabaseClient _client;

  Map<String, dynamic> _map(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('Unexpected Finance response payload.');
  }

  List<Map<String, dynamic>> _rows(Object? value) {
    if (value is! List) throw const FormatException('Expected a Finance row list.');
    return value.map(_map).toList(growable: false);
  }

  String _string(Map<String, dynamic> row, String key) {
    final value = row[key];
    if (value == null) throw FormatException('Missing Finance field: $key');
    return value.toString();
  }

  DateTime _date(Map<String, dynamic> row, String key) =>
      DateTime.parse(_string(row, key)).toLocal();

  FinanceAccount _account(Map<String, dynamic> row) => FinanceAccount(
        id: _string(row, 'id'),
        name: _string(row, 'name'),
        kind: FinanceAccountKind.values.firstWhere(
          (v) => financeAccountKindValue(v) == _string(row, 'account_kind'),
        ),
        currencyCode: _string(row, 'currency_code'),
        assignedToUid: _string(row, 'assigned_to_uid'),
        isActive: row['is_active'] == true,
      );

  FinanceCategory _category(Map<String, dynamic> row) => FinanceCategory(
        id: _string(row, 'id'),
        name: _string(row, 'name'),
        kind: FinanceTransactionKind.values.firstWhere(
          (v) => financeTransactionKindValue(v) == _string(row, 'transaction_kind'),
        ),
        isActive: row['is_active'] == true,
      );

  FinanceTransaction _transaction(Map<String, dynamic> row) => FinanceTransaction(
        id: _string(row, 'id'),
        kind: FinanceTransactionKind.values.firstWhere(
          (v) => financeTransactionKindValue(v) == _string(row, 'transaction_kind'),
        ),
        amount: _string(row, 'amount'),
        currencyCode: _string(row, 'currency_code'),
        effectiveAt: _date(row, 'effective_at'),
        accountId: _string(row, 'account_id'),
        assignedToUid: _string(row, 'assigned_to_uid'),
        createdByUid: _string(row, 'created_by_uid'),
        categoryId: row['category_id']?.toString(),
        description: row['description']?.toString(),
        transferToAccountId: row['transfer_to_account_id']?.toString(),
        isArchived: row['is_archived'] == true,
      );

  FinanceLedgerEntry _ledgerEntry(Map<String, dynamic> row) => FinanceLedgerEntry(
        transactionId: _string(row, 'transaction_id'),
        accountId: _string(row, 'account_id'),
        assignedToUid: _string(row, 'assigned_to_uid'),
        currencyCode: _string(row, 'currency_code'),
        effectiveAt: _date(row, 'effective_at'),
        kind: FinanceTransactionKind.values.firstWhere(
          (v) => financeTransactionKindValue(v) == _string(row, 'transaction_kind'),
        ),
        ledgerLeg: _string(row, 'ledger_leg'),
        signedAmount: _string(row, 'signed_amount'),
        description: row['description']?.toString(),
      );

  FinanceInvoice _invoice(Map<String, dynamic> row) => FinanceInvoice(
        id: _string(row, 'id'),
        invoiceNumber: _string(row, 'invoice_number'),
        issueDate: DateTime.parse(_string(row, 'issue_date')),
        dueDate: DateTime.parse(_string(row, 'due_date')),
        currencyCode: _string(row, 'currency_code'),
        subtotal: _string(row, 'subtotal'),
        discountTotal: _string(row, 'discount_total'),
        taxTotal: _string(row, 'tax_total'),
        total: _string(row, 'total'),
        paidTotal: row['paid_total']?.toString() ?? '0',
        outstandingTotal: row['outstanding_total']?.toString() ?? _string(row, 'total'),
        status: FinanceInvoiceStatus.values.firstWhere(
          (v) => financeInvoiceStatusValue(v) == (row['display_status'] ?? row['status']).toString(),
        ),
        assignedToUid: _string(row, 'assigned_to_uid'),
        createdByUid: _string(row, 'created_by_uid'),
        clientId: row['client_id']?.toString(),
        clientNameSnapshot: row['client_name_snapshot']?.toString(),
      );

  FinanceInvoiceItem _invoiceItem(Map<String, dynamic> row) => FinanceInvoiceItem(
        id: _string(row, 'id'),
        invoiceId: _string(row, 'invoice_id'),
        description: _string(row, 'description'),
        quantity: _string(row, 'quantity'),
        unitPrice: _string(row, 'unit_price'),
        lineTotal: _string(row, 'line_total'),
      );

  FinancePayment _payment(Map<String, dynamic> row) => FinancePayment(
        id: _string(row, 'id'),
        invoiceId: _string(row, 'invoice_id'),
        amount: _string(row, 'amount'),
        currencyCode: _string(row, 'currency_code'),
        paidAt: _date(row, 'paid_at'),
        method: FinancePaymentMethod.values.firstWhere(
          (v) => financePaymentMethodValue(v) == _string(row, 'payment_method'),
        ),
        recordedByUid: _string(row, 'recorded_by_uid'),
        reference: row['reference']?.toString(),
      );

  Map<String, dynamic> _itemDraft(FinanceInvoiceItemDraft item) => {
        'description': item.description,
        'quantity': item.quantity,
        'unit_price': item.unitPrice,
      };

  @override
  Future<List<FinanceAccount>> getAssignedAccounts() async {
    final data = await _client
        .from('finance_accounts')
        .select('id,name,account_kind,currency_code,assigned_to_uid,is_active')
        .eq('is_active', true)
        .isFilter('archived_at', null)
        .order('name');
    return _rows(data).map(_account).toList(growable: false);
  }

  @override
  Future<List<FinanceCategory>> getActiveCategories() async {
    final data = await _client
        .from('finance_categories')
        .select('id,name,transaction_kind,is_active')
        .eq('is_active', true)
        .order('name');
    return _rows(data).map(_category).toList(growable: false);
  }

  @override
  Future<FinanceAccount> saveAccount({
    String? accountId,
    required String name,
    required FinanceAccountKind kind,
    required String currencyCode,
    required String assignedToUid,
    bool isActive = true,
  }) async {
    final result = await _client.rpc('finance_save_account', params: {
      'p_account_id': accountId,
      'p_name': name,
      'p_account_kind': financeAccountKindValue(kind),
      'p_currency_code': currencyCode,
      'p_assigned_to_uid': assignedToUid,
      'p_is_active': isActive,
    });
    return _account(_map(result));
  }

  @override
  Future<void> archiveAccount(String accountId) async {
    await _client.rpc('finance_archive_account', params: {
      'p_account_id': accountId,
    });
  }

  @override
  Future<FinanceCategory> saveCategory({
    String? categoryId,
    required String name,
    required FinanceTransactionKind kind,
    bool isActive = true,
  }) async {
    final result = await _client.rpc('finance_save_category', params: {
      'p_category_id': categoryId,
      'p_name': name,
      'p_transaction_kind': financeTransactionKindValue(kind),
      'p_is_active': isActive,
    });
    return _category(_map(result));
  }

  @override
  Future<void> archiveCategory(String categoryId) async {
    await _client.rpc('finance_archive_category', params: {
      'p_category_id': categoryId,
    });
  }

  @override
  Future<List<FinanceTransaction>> getTransactions({DateTime? from, DateTime? to}) async {
    dynamic query = _client
        .from('finance_transactions')
        .select('id,transaction_kind,amount,currency_code,effective_at,account_id,transfer_to_account_id,category_id,assigned_to_uid,created_by_uid,description,is_archived')
        .eq('is_archived', false);
    if (from != null) query = query.gte('effective_at', from.toUtc().toIso8601String());
    if (to != null) query = query.lt('effective_at', to.toUtc().toIso8601String());
    final data = await query.order('effective_at', ascending: false);
    return _rows(data).map(_transaction).toList(growable: false);
  }

  @override
  Future<List<FinanceLedgerEntry>> getLedgerEntries({
    DateTime? from,
    DateTime? to,
    String? accountId,
    String? currencyCode,
  }) async {
    dynamic query = _client
        .from('finance_transaction_ledger')
        .select('transaction_id,account_id,assigned_to_uid,currency_code,effective_at,transaction_kind,ledger_leg,signed_amount,description');
    if (from != null) query = query.gte('effective_at', from.toUtc().toIso8601String());
    if (to != null) query = query.lt('effective_at', to.toUtc().toIso8601String());
    if (accountId != null && accountId.isNotEmpty) query = query.eq('account_id', accountId);
    if (currencyCode != null && currencyCode.isNotEmpty) query = query.eq('currency_code', currencyCode);
    final data = await query.order('effective_at', ascending: false);
    return _rows(data).map(_ledgerEntry).toList(growable: false);
  }

  @override
  Future<FinanceTransaction> createTransaction(CreateFinanceTransaction command) async {
    final result = await _client.rpc('finance_create_transaction', params: {
      'p_transaction_kind': financeTransactionKindValue(command.kind),
      'p_amount': command.amount,
      'p_currency_code': command.currencyCode,
      'p_effective_at': command.effectiveAt.toUtc().toIso8601String(),
      'p_account_id': command.accountId,
      'p_category_id': command.categoryId,
      'p_description': command.description,
      'p_transfer_to_account_id': command.transferToAccountId,
    });
    return _transaction(_map(result));
  }

  @override
  Future<void> updateAssignedTransaction(UpdateFinanceTransaction command) async {
    await _client.rpc('finance_update_transaction', params: {
      'p_transaction_id': command.id,
      'p_transaction_kind': financeTransactionKindValue(command.kind),
      'p_amount': command.amount,
      'p_currency_code': command.currencyCode,
      'p_effective_at': command.effectiveAt.toUtc().toIso8601String(),
      'p_account_id': command.accountId,
      'p_category_id': command.categoryId,
      'p_description': command.description,
      'p_transfer_to_account_id': command.transferToAccountId,
    });
  }

  @override
  Future<void> archiveAssignedTransaction(String transactionId) async {
    await _client.rpc('finance_archive_transaction', params: {
      'p_transaction_id': transactionId,
    });
  }

  @override
  Future<List<FinanceInvoice>> getInvoices({DateTime? from, DateTime? to}) async {
    dynamic query = _client
        .from('finance_invoice_reporting')
        .select('id,invoice_number,client_id,client_name_snapshot,issue_date,due_date,currency_code,subtotal,discount_total,tax_total,total,status,display_status,paid_total,outstanding_total,assigned_to_uid,created_by_uid');
    if (from != null) query = query.gte('issue_date', from.toIso8601String().split('T').first);
    if (to != null) query = query.lte('issue_date', to.toIso8601String().split('T').first);
    final data = await query.order('issue_date', ascending: false);
    return _rows(data).map(_invoice).toList(growable: false);
  }

  @override
  Future<List<FinanceInvoiceItem>> getInvoiceItems(String invoiceId) async {
    final data = await _client
        .from('finance_invoice_items')
        .select('id,invoice_id,description,quantity,unit_price,line_total')
        .eq('invoice_id', invoiceId)
        .order('created_at');
    return _rows(data).map(_invoiceItem).toList(growable: false);
  }

  @override
  Future<List<FinancePayment>> getInvoicePayments(String invoiceId) async {
    final data = await _client
        .from('finance_payments')
        .select('id,invoice_id,amount,currency_code,paid_at,payment_method,recorded_by_uid,reference')
        .eq('invoice_id', invoiceId)
        .order('paid_at', ascending: false);
    return _rows(data).map(_payment).toList(growable: false);
  }

  @override
  Future<FinanceInvoice> createDraftInvoice(CreateFinanceInvoice command) async {
    final result = await _client.rpc('finance_create_draft_invoice', params: {
      'p_due_date': command.dueDate.toIso8601String().split('T').first,
      'p_currency_code': command.currencyCode,
      'p_client_id': command.clientId,
      'p_items': command.items.map(_itemDraft).toList(growable: false),
    });
    return _invoice(_map(result));
  }

  @override
  Future<void> updateDraftInvoice({
    required String invoiceId,
    required DateTime dueDate,
    required String currencyCode,
    required List<FinanceInvoiceItemDraft> items,
    String? clientId,
  }) async {
    await _client.rpc('finance_update_draft_invoice', params: {
      'p_invoice_id': invoiceId,
      'p_due_date': dueDate.toIso8601String().split('T').first,
      'p_currency_code': currencyCode,
      'p_client_id': clientId,
      'p_items': items.map(_itemDraft).toList(growable: false),
    });
  }

  @override
  Future<void> assignInvoice(String invoiceId, String assignedToUid) async {
    await _client.rpc('finance_assign_invoice', params: {
      'p_invoice_id': invoiceId,
      'p_assigned_to_uid': assignedToUid,
    });
  }

  @override
  Future<void> issueInvoice(String invoiceId) async {
    await _client.rpc('finance_issue_invoice', params: {
      'p_invoice_id': invoiceId,
    });
  }

  @override
  Future<void> cancelInvoice(String invoiceId) async {
    await _client.rpc('finance_cancel_invoice', params: {
      'p_invoice_id': invoiceId,
    });
  }

  @override
  Future<FinancePayment> recordInvoicePayment(RecordFinanceInvoicePayment command) async {
    final result = await _client.rpc('finance_record_invoice_payment', params: {
      'p_invoice_id': command.invoiceId,
      'p_amount': command.amount,
      'p_currency_code': command.currencyCode,
      'p_paid_at': command.paidAt.toUtc().toIso8601String(),
      'p_payment_method': financePaymentMethodValue(command.method),
      'p_reference': command.reference,
    });
    return _payment(_map(result));
  }
}
