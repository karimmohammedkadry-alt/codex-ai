import '../domain/finance_record.dart';

/// Persistence contract for the operational Finance module.
///
/// Implementations must use caller-scoped reads and trusted database RPCs for
/// every mutation. The Flutter client must never write actor, assignment,
/// invoice totals, invoice number, payment state, or audit metadata.
abstract interface class FinanceRepository {
  Future<List<FinanceAccount>> getAssignedAccounts();
  Future<List<FinanceCategory>> getActiveCategories();
  Future<FinanceAccount> saveAccount({String? accountId, required String name, required FinanceAccountKind kind, required String currencyCode, required String assignedToUid, bool isActive = true});
  Future<void> archiveAccount(String accountId);
  Future<FinanceCategory> saveCategory({String? categoryId, required String name, required FinanceTransactionKind kind, bool isActive = true});
  Future<void> archiveCategory(String categoryId);
  Future<List<FinanceTransaction>> getTransactions({DateTime? from, DateTime? to});
  Future<List<FinanceLedgerEntry>> getLedgerEntries({DateTime? from, DateTime? to, String? accountId, String? currencyCode});
  Future<FinanceTransaction> createTransaction(CreateFinanceTransaction command);
  Future<void> updateAssignedTransaction(UpdateFinanceTransaction command);
  Future<void> archiveAssignedTransaction(String transactionId);

  Future<List<FinanceInvoice>> getInvoices({DateTime? from, DateTime? to});
  Future<List<FinanceInvoiceItem>> getInvoiceItems(String invoiceId);
  Future<List<FinancePayment>> getInvoicePayments(String invoiceId);
  Future<FinanceInvoice> createDraftInvoice(CreateFinanceInvoice command);
  Future<void> updateDraftInvoice({
    required String invoiceId,
    required DateTime dueDate,
    required String currencyCode,
    required List<FinanceInvoiceItemDraft> items,
    String? clientId,
  });
  Future<void> assignInvoice(String invoiceId, String assignedToUid);
  Future<void> issueInvoice(String invoiceId);
  Future<void> cancelInvoice(String invoiceId);
  Future<FinancePayment> recordInvoicePayment(RecordFinanceInvoicePayment command);
}
