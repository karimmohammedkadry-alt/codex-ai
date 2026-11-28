import '../domain/finance_record.dart';

/// Persistence contract for the operational Finance module.
///
/// Implementations must rely on server-side authorization/RLS. The client
/// must not supply trusted actor identity or widen assigned-row visibility.
abstract interface class FinanceRepository {
  Future<List<FinanceAccount>> getAssignedAccounts();
  Future<List<FinanceCategory>> getActiveCategories();
  Future<List<FinanceTransaction>> getTransactions({DateTime? from, DateTime? to});
  Future<FinanceTransaction> createTransaction(CreateFinanceTransaction command);
  Future<void> updateAssignedTransaction(UpdateFinanceTransaction command);
  Future<void> archiveAssignedTransaction(String transactionId);

  Future<List<FinanceInvoice>> getInvoices({DateTime? from, DateTime? to});
  Future<FinanceInvoice> createDraftInvoice({
    required FinanceInvoice invoice,
    required List<FinanceInvoiceItem> items,
  });
  Future<void> updateDraftInvoice({
    required FinanceInvoice invoice,
    required List<FinanceInvoiceItem> items,
  });
  Future<FinancePayment> recordInvoicePayment(FinancePayment payment);
}
