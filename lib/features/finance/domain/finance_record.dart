/// Operational Finance domain contracts.
///
/// Monetary values are decimal strings (for example "1250.00") so the
/// client never converts persisted money through binary floating point.
/// PostgreSQL NUMERIC remains authoritative for arithmetic and constraints.
enum FinanceTransactionKind { income, expense, transfer }
enum FinanceAccountKind { cash, bank, wallet }
enum FinanceInvoiceStatus { draft, issued, partiallyPaid, paid, overdue, cancelled }
enum FinancePaymentMethod { cash, bankTransfer, card, wallet, other }

String financeTransactionKindValue(FinanceTransactionKind value) => switch (value) {
  FinanceTransactionKind.income => 'income',
  FinanceTransactionKind.expense => 'expense',
  FinanceTransactionKind.transfer => 'transfer',
};

String financeAccountKindValue(FinanceAccountKind value) => switch (value) {
  FinanceAccountKind.cash => 'cash',
  FinanceAccountKind.bank => 'bank',
  FinanceAccountKind.wallet => 'wallet',
};

String financeInvoiceStatusValue(FinanceInvoiceStatus value) => switch (value) {
  FinanceInvoiceStatus.draft => 'draft',
  FinanceInvoiceStatus.issued => 'issued',
  FinanceInvoiceStatus.partiallyPaid => 'partially_paid',
  FinanceInvoiceStatus.paid => 'paid',
  FinanceInvoiceStatus.overdue => 'overdue',
  FinanceInvoiceStatus.cancelled => 'cancelled',
};

String financePaymentMethodValue(FinancePaymentMethod value) => switch (value) {
  FinancePaymentMethod.cash => 'cash',
  FinancePaymentMethod.bankTransfer => 'bank_transfer',
  FinancePaymentMethod.card => 'card',
  FinancePaymentMethod.wallet => 'wallet',
  FinancePaymentMethod.other => 'other',
};

/// Validates a positive decimal string without parsing it as double.
bool isPositiveFinanceDecimal(String value) =>
    RegExp(r'^(?:0|[1-9]\d*)(?:\.\d+)?$').hasMatch(value.trim()) &&
    RegExp(r'[1-9]').hasMatch(value.replaceAll('.', ''));

bool isFinanceCurrencyCode(String value) =>
    RegExp(r'^[A-Z]{3}$').hasMatch(value);

/// Adds PostgreSQL NUMERIC strings exactly, without converting through double.
String sumFinanceDecimalStrings(Iterable<String> values) {
  final parsed = <({BigInt coefficient, int scale})>[];
  var maxScale = 0;
  final pattern = RegExp('^(-?)(0|[1-9][0-9]*)(?:\\.([0-9]+))?$');
  for (final raw in values) {
    final value = raw.trim();
    final match = pattern.firstMatch(value);
    if (match == null) throw FormatException('Invalid finance decimal', raw);
    final fraction = match.group(3) ?? '';
    var coefficient = BigInt.parse('${match.group(2)}$fraction');
    if (match.group(1) == '-') coefficient = -coefficient;
    parsed.add((coefficient: coefficient, scale: fraction.length));
    if (fraction.length > maxScale) maxScale = fraction.length;
  }
  if (parsed.isEmpty) return '0';
  var total = BigInt.zero;
  for (final item in parsed) {
    total += item.coefficient * BigInt.from(10).pow(maxScale - item.scale);
  }
  if (total == BigInt.zero) return '0';
  final negative = total.isNegative;
  final digits = total.abs().toString().padLeft(maxScale + 1, '0');
  if (maxScale == 0) return '${negative ? '-' : ''}$digits';
  final whole = digits.substring(0, digits.length - maxScale);
  final fraction = digits.substring(digits.length - maxScale).replaceFirst(RegExp('0+$'), '');
  return '${negative ? '-' : ''}$whole${fraction.isEmpty ? '' : '.$fraction'}';
}

class FinanceAccount {
  const FinanceAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.assignedToUid,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceAccountKind kind;
  final String currencyCode;
  final String assignedToUid;
  final bool isActive;
}

class FinanceCategory {
  const FinanceCategory({
    required this.id,
    required this.name,
    required this.kind,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceTransactionKind kind;
  final bool isActive;
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    required this.assignedToUid,
    required this.createdByUid,
    this.categoryId,
    this.description,
    this.transferToAccountId,
    this.isArchived = false,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String assignedToUid;
  final String createdByUid;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
  final bool isArchived;
}

/// A signed account-ledger leg read from the security-invoker SQL view.
/// Transfers appear as one negative source leg and one positive destination leg.
class FinanceLedgerEntry {
  const FinanceLedgerEntry({
    required this.transactionId,
    required this.accountId,
    required this.assignedToUid,
    required this.currencyCode,
    required this.effectiveAt,
    required this.kind,
    required this.ledgerLeg,
    required this.signedAmount,
    this.description,
  });

  final String transactionId;
  final String accountId;
  final String assignedToUid;
  final String currencyCode;
  final DateTime effectiveAt;
  final FinanceTransactionKind kind;
  final String ledgerLeg;
  final String signedAmount;
  final String? description;
}

class FinanceInvoice {
  const FinanceInvoice({
    required this.id,
    required this.invoiceNumber,
    required this.issueDate,
    required this.dueDate,
    required this.currencyCode,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.status,
    required this.assignedToUid,
    required this.createdByUid,
    this.paidTotal = '0',
    this.outstandingTotal,
    this.clientId,
    this.clientNameSnapshot,
  });

  final String id;
  final String invoiceNumber;
  final DateTime issueDate;
  final DateTime dueDate;
  final String currencyCode;
  final String subtotal;
  final String discountTotal;
  final String taxTotal;
  final String total;
  final String paidTotal;
  final String? outstandingTotal;
  final FinanceInvoiceStatus status;
  final String assignedToUid;
  final String createdByUid;
  final String? clientId;
  final String? clientNameSnapshot;
}

class FinanceInvoiceItem {
  const FinanceInvoiceItem({
    required this.id,
    required this.invoiceId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String id;
  final String invoiceId;
  final String description;
  /// Decimal string to avoid binary floating-point quantity rounding.
  final String quantity;
  final String unitPrice;
  final String lineTotal;
}

class FinancePayment {
  const FinancePayment({
    required this.id,
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    required this.recordedByUid,
    this.reference,
  });

  final String id;
  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String recordedByUid;
  final String? reference;
}

/// Client command for creating a transaction. Actor and assignment are
/// deliberately omitted: the trusted server derives both from auth context.
class CreateFinanceTransaction {
  const CreateFinanceTransaction({
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}

/// Invoice item input. Server-side code must calculate line totals.
class FinanceInvoiceItemDraft {
  const FinanceInvoiceItemDraft({
    required this.description,
    required this.quantity,
    required this.unitPrice,
  });

  final String description;
  final String quantity;
  final String unitPrice;
}

/// Draft invoice command intentionally excludes invoice number, totals,
/// status, actor UID and assigned UID; those are server-owned values.
class CreateFinanceInvoice {
  const CreateFinanceInvoice({
    required this.dueDate,
    required this.currencyCode,
    required this.items,
    this.clientId,
  });

  final DateTime dueDate;
  final String currencyCode;
  final List<FinanceInvoiceItemDraft> items;
  final String? clientId;
}

/// Payment command omits recordedByUid; the server derives the actor.
class RecordFinanceInvoicePayment {
  const RecordFinanceInvoicePayment({
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    this.reference,
  });

  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String? reference;
}

/// Update command excludes assignment and creator fields so Admin cannot
/// transfer ownership through a client payload.
class UpdateFinanceTransaction {
  const UpdateFinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}
).hasMatch(value);

/// Adds PostgreSQL NUMERIC strings exactly, without converting through double.
String sumFinanceDecimalStrings(Iterable<String> values) {
  final parsed = <({BigInt coefficient, int scale})>[];
  var maxScale = 0;
  final pattern = RegExp(r'^(-?)(0|[1-9]\\d*)(?:\\.(\\d+))?
class FinanceAccount {
  const FinanceAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.assignedToUid,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceAccountKind kind;
  final String currencyCode;
  final String assignedToUid;
  final bool isActive;
}

class FinanceCategory {
  const FinanceCategory({
    required this.id,
    required this.name,
    required this.kind,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceTransactionKind kind;
  final bool isActive;
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    required this.assignedToUid,
    required this.createdByUid,
    this.categoryId,
    this.description,
    this.transferToAccountId,
    this.isArchived = false,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String assignedToUid;
  final String createdByUid;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
  final bool isArchived;
}

/// A signed account-ledger leg read from the security-invoker SQL view.
/// Transfers appear as one negative source leg and one positive destination leg.
class FinanceLedgerEntry {
  const FinanceLedgerEntry({
    required this.transactionId,
    required this.accountId,
    required this.assignedToUid,
    required this.currencyCode,
    required this.effectiveAt,
    required this.kind,
    required this.ledgerLeg,
    required this.signedAmount,
    this.description,
  });

  final String transactionId;
  final String accountId;
  final String assignedToUid;
  final String currencyCode;
  final DateTime effectiveAt;
  final FinanceTransactionKind kind;
  final String ledgerLeg;
  final String signedAmount;
  final String? description;
}

class FinanceInvoice {
  const FinanceInvoice({
    required this.id,
    required this.invoiceNumber,
    required this.issueDate,
    required this.dueDate,
    required this.currencyCode,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.status,
    required this.assignedToUid,
    required this.createdByUid,
    this.paidTotal = '0',
    this.outstandingTotal,
    this.clientId,
    this.clientNameSnapshot,
  });

  final String id;
  final String invoiceNumber;
  final DateTime issueDate;
  final DateTime dueDate;
  final String currencyCode;
  final String subtotal;
  final String discountTotal;
  final String taxTotal;
  final String total;
  final String paidTotal;
  final String? outstandingTotal;
  final FinanceInvoiceStatus status;
  final String assignedToUid;
  final String createdByUid;
  final String? clientId;
  final String? clientNameSnapshot;
}

class FinanceInvoiceItem {
  const FinanceInvoiceItem({
    required this.id,
    required this.invoiceId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String id;
  final String invoiceId;
  final String description;
  /// Decimal string to avoid binary floating-point quantity rounding.
  final String quantity;
  final String unitPrice;
  final String lineTotal;
}

class FinancePayment {
  const FinancePayment({
    required this.id,
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    required this.recordedByUid,
    this.reference,
  });

  final String id;
  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String recordedByUid;
  final String? reference;
}

/// Client command for creating a transaction. Actor and assignment are
/// deliberately omitted: the trusted server derives both from auth context.
class CreateFinanceTransaction {
  const CreateFinanceTransaction({
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}

/// Invoice item input. Server-side code must calculate line totals.
class FinanceInvoiceItemDraft {
  const FinanceInvoiceItemDraft({
    required this.description,
    required this.quantity,
    required this.unitPrice,
  });

  final String description;
  final String quantity;
  final String unitPrice;
}

/// Draft invoice command intentionally excludes invoice number, totals,
/// status, actor UID and assigned UID; those are server-owned values.
class CreateFinanceInvoice {
  const CreateFinanceInvoice({
    required this.dueDate,
    required this.currencyCode,
    required this.items,
    this.clientId,
  });

  final DateTime dueDate;
  final String currencyCode;
  final List<FinanceInvoiceItemDraft> items;
  final String? clientId;
}

/// Payment command omits recordedByUid; the server derives the actor.
class RecordFinanceInvoicePayment {
  const RecordFinanceInvoicePayment({
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    this.reference,
  });

  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String? reference;
}

/// Update command excludes assignment and creator fields so Admin cannot
/// transfer ownership through a client payload.
class UpdateFinanceTransaction {
  const UpdateFinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}
);
  for (final raw in values) {
    final value = raw.trim();
    final match = pattern.firstMatch(value);
    if (match == null) throw FormatException('Invalid finance decimal', raw);
    final fraction = match.group(3) ?? '';
    final digits = '${match.group(2)}$fraction';
    var coefficient = BigInt.parse(digits);
    if (match.group(1) == '-') coefficient = -coefficient;
    parsed.add((coefficient: coefficient, scale: fraction.length));
    if (fraction.length > maxScale) maxScale = fraction.length;
  }
  if (parsed.isEmpty) return '0';
  final factor = BigInt.from(10).pow(maxScale);
  var total = BigInt.zero;
  for (final item in parsed) {
    total += item.coefficient * BigInt.from(10).pow(maxScale - item.scale);
  }
  if (total == BigInt.zero) return '0';
  final negative = total.isNegative;
  final digits = total.abs().toString().padLeft(maxScale + 1, '0');
  if (maxScale == 0) return '${negative ? '-' : ''}$digits';
  final whole = digits.substring(0, digits.length - maxScale);
  final fraction = digits.substring(digits.length - maxScale).replaceFirst(RegExp(r'0+
class FinanceAccount {
  const FinanceAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.assignedToUid,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceAccountKind kind;
  final String currencyCode;
  final String assignedToUid;
  final bool isActive;
}

class FinanceCategory {
  const FinanceCategory({
    required this.id,
    required this.name,
    required this.kind,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceTransactionKind kind;
  final bool isActive;
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    required this.assignedToUid,
    required this.createdByUid,
    this.categoryId,
    this.description,
    this.transferToAccountId,
    this.isArchived = false,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String assignedToUid;
  final String createdByUid;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
  final bool isArchived;
}

/// A signed account-ledger leg read from the security-invoker SQL view.
/// Transfers appear as one negative source leg and one positive destination leg.
class FinanceLedgerEntry {
  const FinanceLedgerEntry({
    required this.transactionId,
    required this.accountId,
    required this.assignedToUid,
    required this.currencyCode,
    required this.effectiveAt,
    required this.kind,
    required this.ledgerLeg,
    required this.signedAmount,
    this.description,
  });

  final String transactionId;
  final String accountId;
  final String assignedToUid;
  final String currencyCode;
  final DateTime effectiveAt;
  final FinanceTransactionKind kind;
  final String ledgerLeg;
  final String signedAmount;
  final String? description;
}

class FinanceInvoice {
  const FinanceInvoice({
    required this.id,
    required this.invoiceNumber,
    required this.issueDate,
    required this.dueDate,
    required this.currencyCode,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.status,
    required this.assignedToUid,
    required this.createdByUid,
    this.paidTotal = '0',
    this.outstandingTotal,
    this.clientId,
    this.clientNameSnapshot,
  });

  final String id;
  final String invoiceNumber;
  final DateTime issueDate;
  final DateTime dueDate;
  final String currencyCode;
  final String subtotal;
  final String discountTotal;
  final String taxTotal;
  final String total;
  final String paidTotal;
  final String? outstandingTotal;
  final FinanceInvoiceStatus status;
  final String assignedToUid;
  final String createdByUid;
  final String? clientId;
  final String? clientNameSnapshot;
}

class FinanceInvoiceItem {
  const FinanceInvoiceItem({
    required this.id,
    required this.invoiceId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String id;
  final String invoiceId;
  final String description;
  /// Decimal string to avoid binary floating-point quantity rounding.
  final String quantity;
  final String unitPrice;
  final String lineTotal;
}

class FinancePayment {
  const FinancePayment({
    required this.id,
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    required this.recordedByUid,
    this.reference,
  });

  final String id;
  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String recordedByUid;
  final String? reference;
}

/// Client command for creating a transaction. Actor and assignment are
/// deliberately omitted: the trusted server derives both from auth context.
class CreateFinanceTransaction {
  const CreateFinanceTransaction({
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}

/// Invoice item input. Server-side code must calculate line totals.
class FinanceInvoiceItemDraft {
  const FinanceInvoiceItemDraft({
    required this.description,
    required this.quantity,
    required this.unitPrice,
  });

  final String description;
  final String quantity;
  final String unitPrice;
}

/// Draft invoice command intentionally excludes invoice number, totals,
/// status, actor UID and assigned UID; those are server-owned values.
class CreateFinanceInvoice {
  const CreateFinanceInvoice({
    required this.dueDate,
    required this.currencyCode,
    required this.items,
    this.clientId,
  });

  final DateTime dueDate;
  final String currencyCode;
  final List<FinanceInvoiceItemDraft> items;
  final String? clientId;
}

/// Payment command omits recordedByUid; the server derives the actor.
class RecordFinanceInvoicePayment {
  const RecordFinanceInvoicePayment({
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    this.reference,
  });

  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String? reference;
}

/// Update command excludes assignment and creator fields so Admin cannot
/// transfer ownership through a client payload.
class UpdateFinanceTransaction {
  const UpdateFinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}
), '');
  return '${negative ? '-' : ''}$whole${fraction.isEmpty ? '' : '.$fraction'}';
}

class FinanceAccount {
  const FinanceAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.currencyCode,
    required this.assignedToUid,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceAccountKind kind;
  final String currencyCode;
  final String assignedToUid;
  final bool isActive;
}

class FinanceCategory {
  const FinanceCategory({
    required this.id,
    required this.name,
    required this.kind,
    required this.isActive,
  });

  final String id;
  final String name;
  final FinanceTransactionKind kind;
  final bool isActive;
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    required this.assignedToUid,
    required this.createdByUid,
    this.categoryId,
    this.description,
    this.transferToAccountId,
    this.isArchived = false,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String assignedToUid;
  final String createdByUid;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
  final bool isArchived;
}

/// A signed account-ledger leg read from the security-invoker SQL view.
/// Transfers appear as one negative source leg and one positive destination leg.
class FinanceLedgerEntry {
  const FinanceLedgerEntry({
    required this.transactionId,
    required this.accountId,
    required this.assignedToUid,
    required this.currencyCode,
    required this.effectiveAt,
    required this.kind,
    required this.ledgerLeg,
    required this.signedAmount,
    this.description,
  });

  final String transactionId;
  final String accountId;
  final String assignedToUid;
  final String currencyCode;
  final DateTime effectiveAt;
  final FinanceTransactionKind kind;
  final String ledgerLeg;
  final String signedAmount;
  final String? description;
}

class FinanceInvoice {
  const FinanceInvoice({
    required this.id,
    required this.invoiceNumber,
    required this.issueDate,
    required this.dueDate,
    required this.currencyCode,
    required this.subtotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.total,
    required this.status,
    required this.assignedToUid,
    required this.createdByUid,
    this.paidTotal = '0',
    this.outstandingTotal,
    this.clientId,
    this.clientNameSnapshot,
  });

  final String id;
  final String invoiceNumber;
  final DateTime issueDate;
  final DateTime dueDate;
  final String currencyCode;
  final String subtotal;
  final String discountTotal;
  final String taxTotal;
  final String total;
  final String paidTotal;
  final String? outstandingTotal;
  final FinanceInvoiceStatus status;
  final String assignedToUid;
  final String createdByUid;
  final String? clientId;
  final String? clientNameSnapshot;
}

class FinanceInvoiceItem {
  const FinanceInvoiceItem({
    required this.id,
    required this.invoiceId,
    required this.description,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String id;
  final String invoiceId;
  final String description;
  /// Decimal string to avoid binary floating-point quantity rounding.
  final String quantity;
  final String unitPrice;
  final String lineTotal;
}

class FinancePayment {
  const FinancePayment({
    required this.id,
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    required this.recordedByUid,
    this.reference,
  });

  final String id;
  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String recordedByUid;
  final String? reference;
}

/// Client command for creating a transaction. Actor and assignment are
/// deliberately omitted: the trusted server derives both from auth context.
class CreateFinanceTransaction {
  const CreateFinanceTransaction({
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}

/// Invoice item input. Server-side code must calculate line totals.
class FinanceInvoiceItemDraft {
  const FinanceInvoiceItemDraft({
    required this.description,
    required this.quantity,
    required this.unitPrice,
  });

  final String description;
  final String quantity;
  final String unitPrice;
}

/// Draft invoice command intentionally excludes invoice number, totals,
/// status, actor UID and assigned UID; those are server-owned values.
class CreateFinanceInvoice {
  const CreateFinanceInvoice({
    required this.dueDate,
    required this.currencyCode,
    required this.items,
    this.clientId,
  });

  final DateTime dueDate;
  final String currencyCode;
  final List<FinanceInvoiceItemDraft> items;
  final String? clientId;
}

/// Payment command omits recordedByUid; the server derives the actor.
class RecordFinanceInvoicePayment {
  const RecordFinanceInvoicePayment({
    required this.invoiceId,
    required this.amount,
    required this.currencyCode,
    required this.paidAt,
    required this.method,
    this.reference,
  });

  final String invoiceId;
  final String amount;
  final String currencyCode;
  final DateTime paidAt;
  final FinancePaymentMethod method;
  final String? reference;
}

/// Update command excludes assignment and creator fields so Admin cannot
/// transfer ownership through a client payload.
class UpdateFinanceTransaction {
  const UpdateFinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.effectiveAt,
    required this.accountId,
    this.categoryId,
    this.description,
    this.transferToAccountId,
  });

  final String id;
  final FinanceTransactionKind kind;
  final String amount;
  final String currencyCode;
  final DateTime effectiveAt;
  final String accountId;
  final String? categoryId;
  final String? description;
  final String? transferToAccountId;
}
