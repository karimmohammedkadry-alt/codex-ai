import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:typed_data';
import 'package:excel_plus/excel_plus.dart' hide Border;
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/excel_export_codec.dart';
import '../../../core/utils/uuid.dart';
import '../data/project_payment_attempt_store.dart';
import '../data/payment_reversal_attempt_store.dart';
import '../../attendance/presentation/attendance_cairo_business_date_provider.dart';

String _money(num? value, String? currency) =>
    '${(value ?? 0).toStringAsFixed(2)} ${(currency ?? 'EGP').toUpperCase()}';

Map<String, double> _totalsForMetric(
  List<Map<String, dynamic>> rows,
  String metricKey,
) {
  final totals = <String, double>{};
  for (final row in rows.where((row) => row['metric_key'] == metricKey)) {
    final currency = (row['currency'] as String? ?? 'EGP').toUpperCase();
    final rawAmount = row['total_amount'];
    final amount = rawAmount is num
        ? rawAmount.toDouble()
        : double.tryParse(rawAmount?.toString() ?? '') ?? 0;
    totals[currency] = (totals[currency] ?? 0) + amount;
  }
  return totals;
}

String _currencySummary(Map<String, double> totals) {
  if (totals.isEmpty) return '0.00 EGP';
  final entries = totals.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return entries
      .map((entry) => '${entry.value.toStringAsFixed(2)} ${entry.key}')
      .join(' • ');
}

Map<String, double> _subtractCurrencyTotals(
  Map<String, double> left,
  Map<String, double> right,
) {
  final result = <String, double>{};
  for (final currency in {...left.keys, ...right.keys}) {
    result[currency] = (left[currency] ?? 0) - (right[currency] ?? 0);
  }
  return result;
}

Future<List<Map<String, dynamic>>> _loadFinanceRowsPaged(
  dynamic client, {
  required String table,
  required String columns,
  required String orderColumn,
  bool ascending = true,
}) async {
  const pageSize = 500;
  final output = <Map<String, dynamic>>[];
  var offset = 0;
  while (true) {
    final page = await client.from(table).select(columns)
        .order(orderColumn, ascending: ascending)
        .order('id', ascending: true)
        .range(offset, offset + pageSize - 1);
    output.addAll(page.map((row) => Map<String, dynamic>.from(row)));
    if (page.length < pageSize) break;
    offset += page.length as int;
  }
  return output;
}

class FinanceOperationsPanel extends ConsumerStatefulWidget {
  const FinanceOperationsPanel({super.key});
  @override
  ConsumerState<FinanceOperationsPanel> createState() => _FinanceOperationsPanelState();
}

class _FinanceOperationsPanelState extends ConsumerState<FinanceOperationsPanel> {
  late Future<_FinanceSnapshot> _future;
  // Secure storage preserves uncertain payment requests across page disposal
  // and app restarts, so retrying identical details cannot create a duplicate.
  final ProjectPaymentAttemptStore _projectPaymentAttempts =
      ProjectPaymentAttemptStore();
  final PaymentReversalAttemptStore _paymentReversalAttempts =
      PaymentReversalAttemptStore();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_FinanceSnapshot> _load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('تعذر الاتصال بالخدمة');
    // Load the complete ledger in stable pages; a fixed 50-row cap made
    // older collections and expenses disappear from the finance workspace.
    final coreResults = await Future.wait([
      _fetchAllFinanceRows('client_payments', 'created_at'),
      _fetchAllFinanceRows('operational_expenses', 'expense_date'),
      _loadPaymentReversals(client),
    ]);
    // Names are display-only enrichments; a missing clients/projects permission
    // must not make the finance ledger itself unavailable.
    final policy = await ref.read(accessPolicyProvider.future);
    var clients = <Map<String, dynamic>>[];
    var projects = <Map<String, dynamic>>[];
    if (policy.allows(CodexPermission.viewClients) ||
        policy.allows(CodexPermission.manageClients)) {
      try {
        clients = await _loadFinanceRowsPaged(
          client, table: 'clients', columns: 'id,full_name', orderColumn: 'full_name',
        );
      } catch (_) {}
    }
    if (policy.allows(CodexPermission.viewProjects) ||
        policy.allows(CodexPermission.manageProjects)) {
      try {
        projects = await _loadFinanceRowsPaged(
          client, table: 'projects', columns: 'id,name', orderColumn: 'name',
        );
      } catch (_) {}
    }
    final rawSummary = await client.rpc('codex_finance_dashboard_totals');
    final summary = (rawSummary as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    return _FinanceSnapshot(
      payments: coreResults[0].map((e) => Map<String, dynamic>.from(e)).toList(),
      expenses: coreResults[1].map((e) => Map<String, dynamic>.from(e)).toList(),
      clients: clients,
      projects: projects,
      reversals: coreResults[2].map((e) => Map<String, dynamic>.from(e)).toList(),
      summary: summary,
    );
  }

  Future<List<Map<String, dynamic>>> _loadPaymentReversals(dynamic client) async {
    const pageSize = 500;
    final output = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      final rows = await client
          .from('client_payment_reversals')
          .select('id,payment_id,invoice_id,project_id,request_key,amount,currency,reason,reference,status,requested_by_uid,reviewed_by_uid,reviewed_at,created_at')
          .order('created_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      output.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      if (rows.length < pageSize) break;
      offset += rows.length as int;
    }
    return output;
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<List<Map<String, dynamic>>> _fetchAllFinanceRows(String table, String orderColumn) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
    final output = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      final response = await client
          .from(table)
          .select()
          .order(orderColumn, ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + 999);
      final page = response.map((row) => Map<String, dynamic>.from(row)).toList();
      output.addAll(page);
      if (page.length < 1000) break;
      offset += page.length;
    }
    return output;
  }

  Future<void> _exportFinanceReports() async {
    try {
      final client = ref.read(supabaseClientProvider);
      if (client == null) throw StateError('تعذر الاتصال بالخدمة.');
      final results = await Future.wait([
        _fetchAllFinanceRows('client_payments', 'created_at'),
        _fetchAllFinanceRows('operational_expenses', 'expense_date'),
        _fetchAllFinanceRows('project_financials', 'created_at'),
        _fetchAllFinanceRows('client_payment_reversals', 'created_at'),
      ]);
      final payments = results[0];
      final expenses = results[1];
      final projects = results[2];
      final reversals = results[3];

      final book = Excel.createExcel();
      book.rename('Sheet1', 'Payments');
      void writeSheet(String name, Map<String, String> columns, List<Map<String, dynamic>> rows) {
        final sheet = book[name];
        sheet.appendRow(excelExportHeaderValues(columns).map((label) => TextCellValue(label)).toList());
        for (final row in rows) {
          sheet.appendRow(excelExportRowValues(columns, row).map((value) => TextCellValue(value)).toList());
        }
      }

      writeSheet('Payments', financePaymentExcelColumns, payments);
      writeSheet('Expenses', financeExpenseExcelColumns, expenses);
      writeSheet('Project Financials', projectFinancialExcelColumns, projects);
      writeSheet('Reversals', {
        'id': 'معرف طلب العكس',
        'request_key': 'مفتاح منع التكرار',
        'payment_id': 'معرف الدفعة الأصلية',
        'invoice_id': 'معرف الفاتورة',
        'project_id': 'معرف المشروع',
        'amount': 'مبلغ العكس',
        'currency': 'العملة',
        'reason': 'السبب',
        'reference': 'المرجع',
        'status': 'الحالة',
        'requested_by_uid': 'مقدم الطلب',
        'reviewed_by_uid': 'المراجع',
        'reviewed_at': 'تاريخ المراجعة',
        'created_at': 'تاريخ الطلب',
      }, reversals);

      final bytes = book.encode();
      if (bytes == null || bytes.isEmpty) throw StateError('تعذر إنشاء ملف Excel.');
      final rowCount = payments.length + expenses.length + projects.length + reversals.length;
      await client.rpc('log_client_export', params: {
        'p_export_type': 'report',
        'p_row_count': rowCount,
        'p_filters': {
          'module': 'finance',
          'tables': ['client_payments','operational_expenses','project_financials','client_payment_reversals'],
          'pagination': 1000,
          'scope': 'rows_visible_under_rls',
        },
      });
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(bytes),
            name: 'CODEX_Financial_Reports.xlsx',
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        text: 'تقارير CODEX المالية — $rowCount سجل',
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تم تجهيز التقرير المالي بعدد $rowCount سجل.'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر تصدير التقارير المالية. تحقق من الصلاحيات والاتصال وحاول مرة أخرى.'))),
        );
      }
    }
  }

  Future<void> _addPayment(_FinanceSnapshot snapshot) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null || !mounted) return;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PaymentDialog(clients: snapshot.clients, projects: snapshot.projects),
    );
    if (data == null || !mounted) return;
    final fingerprint = jsonEncode(data);
    try {
      // Persist before sending. If the response is lost or the app restarts,
      // an identical retry reuses the exact server idempotency key.
      final idempotencyKey = await _projectPaymentAttempts.getOrCreate(
        uid,
        fingerprint,
        createKey: generateUuidV4,
      );
      if (!mounted) return;
      await client.rpc('create_codex_project_payment', params: {
        'p_payment': data,
        'p_idempotency_key': idempotencyKey,
      });
      // A confirmed server write must not be reported as failed if local
      // cleanup fails. Retaining the key makes an identical retry safe.
      try {
        await _projectPaymentAttempts.remove(uid, fingerprint);
      } catch (_) {}
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تسجيل الدفعة.'))));
      }
    } catch (error) {
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تأكيد تسجيل الدفعة. أعد المحاولة بنفس البيانات لتجنب تسجيل دفعة مكررة.'))));
      }
    }
  }

  Future<void> _editExpense(
    Map<String, dynamic> expense,
    List<Map<String, dynamic>> projects,
  ) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ExpenseDialog(initial: expense, projects: projects),
    );
    if (data == null || !mounted) return;
    try {
      final updated = await client
          .from('operational_expenses')
          .update(data)
          .eq('id', expense['id'])
          .select('id')
          .maybeSingle();
      if (updated == null) {
        throw StateError('لم يتم تحديث المصروف؛ قد لا تملك الصلاحية أو أن السجل لم يعد موجودًا.');
      }
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تحديث المصروف.'))));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث المصروف. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _setPaymentStatus(Map<String, dynamic> payment, String status) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final updated = await client.from('client_payments').update({
        'status': status,
        'paid_at': status == 'paid' ? DateTime.now().toUtc().toIso8601String() : null,
      }).eq('id', payment['id']).eq('status', 'pending').select('id').maybeSingle();
      if (updated == null) {
        throw StateError('لم يتم تحديث الدفعة؛ ربما تم تغيير حالتها بالفعل أو لا تملك الصلاحية.');
      }
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, status == 'paid' ? 'تم تأكيد تحصيل الدفعة.' : 'تم إلغاء الدفعة.'))),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر تحديث الدفعة. ربما تغيرت حالتها بالفعل أو لا تملك الصلاحية.'))),
      );
    }
  }

  Future<void> _requestProjectPaymentReversal(
    Map<String, dynamic> payment,
    List<Map<String, dynamic>> reversals,
  ) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    final paymentId = payment['id']?.toString();
    if (client == null || uid == null || paymentId == null || !mounted) return;

    final amount = (payment['amount'] as num?)?.toDouble() ?? 0;
    final reserved = reversals
        .where((row) =>
            row['payment_id'] == paymentId &&
            (row['status'] == 'pending' || row['status'] == 'completed'))
        .fold<double>(0, (sum, row) =>
            sum + ((row['amount'] as num?)?.toDouble() ?? 0));
    final remaining = amount - reserved;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تم طلب عكس كامل المبلغ أو اعتماده بالفعل.'))),
      );
      return;
    }

    final request = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PaymentReversalDialog(
        maximumAmount: remaining,
        currency: payment['currency']?.toString() ?? 'EGP',
      ),
    );
    if (request == null || !mounted) return;

    final fingerprint = jsonEncode([
      paymentId,
      request['amount'],
      request['reason'],
      request['reference'],
    ]);
    try {
      final requestKey = await _paymentReversalAttempts.getOrCreate(
        uid,
        fingerprint,
        createKey: generateUuidV4,
      );
      if (!mounted) return;
      await client.rpc('request_codex_payment_reversal', params: {
        'p_payment_id': paymentId,
        'p_amount': request['amount'],
        'p_reason': request['reason'],
        'p_request_key': requestKey,
        'p_reference': request['reference'],
      });
      // Keep the idempotency key if secure-storage cleanup fails; the
      // server will return the existing request on an identical retry.
      try {
        await _paymentReversalAttempts.remove(uid, fingerprint);
      } catch (_) {}
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تم إرسال طلب عكس الدفعة للمراجعة.'))),
        );
      }
    } catch (error) {
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر إرسال طلب العكس. أعد المحاولة بنفس البيانات لتجنب تكرار الطلب.'))),
        );
      }
    }
  }

  Future<void> _reviewPaymentReversal(
    Map<String, dynamic> reversal,
    String decision,
  ) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null || !mounted) return;
    final approved = decision == 'approved';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(dialogContext, approved ? 'اعتماد عكس الدفعة' : 'رفض طلب العكس')),
        content: Text(codexText(
          dialogContext,
          approved
              ? 'سيتم تسجيل العكس في السجل المالي دون حذف الدفعة الأصلية. هل تريد المتابعة؟'
              : 'سيتم رفض طلب العكس مع الاحتفاظ بسجله. هل تريد المتابعة؟',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(dialogContext, 'رجوع')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(dialogContext, approved ? 'اعتماد' : 'رفض')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await client.rpc('review_codex_payment_reversal', params: {
        'p_reversal_id': reversal['id'],
        'p_decision': decision,
      });
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, approved ? 'تم اعتماد عكس الدفعة.' : 'تم رفض طلب العكس.'))),
        );
      }
    } catch (error) {
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر مراجعة طلب العكس. ربما تمت مراجعته بالفعل أو لا تملك الصلاحية.'))),
        );
      }
    }
  }

  Future<void> _addExpense(List<Map<String, dynamic>> projects) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ExpenseDialog(projects: projects),
    );
    if (data == null || !mounted) return;
    try {
      await client.from('operational_expenses').insert({...data, 'created_by_uid': uid});
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تسجيل المصروف.'))));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تسجيل المصروف. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageFinance) ?? false;
    final canRequestReversal = canManage &&
        (policy?.allows(CodexPermission.viewFinance) ?? false);
    // Export reads finance tables under finance.view RLS and the audit RPC
    // independently requires reports.view. The UI must require both permissions.
    final canExport = (policy?.allows(CodexPermission.viewFinance) ?? false) &&
        (policy?.allows(CodexPermission.viewReports) ?? false);
    return FutureBuilder<_FinanceSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())));
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off_outlined,
                      size: 34, color: Theme.of(context).colorScheme.error),
                  const SizedBox(height: 10),
                  Text(
                    codexText(context, 'تعذر تحميل البيانات المالية الآن. حاول مرة أخرى.'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(codexText(context, 'إعادة المحاولة')),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snapshot.data!;
        final paid = _totalsForMetric(data.summary, 'paid_payments');
        final pending = _totalsForMetric(data.summary, 'pending_payments');
        final expenses = _totalsForMetric(data.summary, 'operational_expenses');
        final netMovement = _subtractCurrencyTotals(paid, expenses);
        final clientNames = {for (final row in data.clients) row['id'] as String: row['full_name'] as String? ?? 'عميل'};
        final projectNames = {for (final row in data.projects) row['id'] as String: row['name'] as String? ?? 'مشروع'};
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(codexText(context, 'المدفوعات والمصروفات'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                if (canExport) IconButton(onPressed: _exportFinanceReports, tooltip: codexText(context, 'تصدير التقارير المالية Excel'), icon: const Icon(Icons.file_download_outlined)),
                IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh)),
              ]),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _FinanceMetric(label: 'إجمالي التحصيلات المسجلة', value: _currencySummary(paid), icon: Icons.payments_outlined),
                _FinanceMetric(label: 'إجمالي الدفعات المعلقة', value: _currencySummary(pending), icon: Icons.hourglass_bottom_rounded),
                _FinanceMetric(label: 'إجمالي المصروفات المسجلة', value: _currencySummary(expenses), icon: Icons.receipt_long_outlined),
                _FinanceMetric(label: 'صافي الحركة النقدية المسجلة', value: _currencySummary(netMovement), icon: Icons.account_balance_wallet_outlined),
              ]),
              if (canManage) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(onPressed: () => _addPayment(data), icon: const Icon(Icons.add), label: Text(codexText(context, 'تسجيل دفعة'))),
                  OutlinedButton.icon(onPressed: () => _addExpense(data.projects), icon: const Icon(Icons.add), label: Text(codexText(context, 'تسجيل مصروف'))),
                ]),
              ],
              Padding(padding: EdgeInsets.only(top: 8), child: Text(codexText(context, 'تُعرض كل عملة بشكل منفصل، وتظهر أحدث السجلات في القوائم التفصيلية.'), style: TextStyle(fontSize: 11, color: Colors.grey))),
              Divider(height: 26),
              Text(codexText(context, 'آخر المدفوعات'), style: TextStyle(fontWeight: FontWeight.w800)),
              if (data.payments.isEmpty) Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text(codexText(context, 'لا توجد مدفوعات مسجلة بعد.'))),
              if (MediaQuery.sizeOf(context).width >= 1000)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [
                      DataColumn(label: Text(codexText(context, 'العميل / المشروع'))),
                      DataColumn(label: Text(codexText(context, 'نوع الدفعة'))),
                      DataColumn(label: Text(codexText(context, 'الحالة'))),
                      DataColumn(label: Text(codexText(context, 'المبلغ'))),
                      DataColumn(label: Text(codexText(context, 'الإجراءات'))),
                    ],
                    rows: data.payments.take(8).map((payment) => DataRow(cells: [
                      DataCell(SizedBox(width: 190, child: Text(
                        clientNames[payment['client_id']] ?? projectNames[payment['project_id']] ?? codexText(context, 'دفعة مشروع'),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                      ))),
                      DataCell(Text(codexText(context, _paymentType(payment['payment_type'])))),
                      DataCell(Text(codexText(context, payment['status'] == 'paid' ? 'مدفوعة' : payment['status'] == 'void' ? 'ملغاة' : 'معلقة'))),
                      DataCell(Text("${(payment['amount'] as num?)?.toStringAsFixed(2) ?? '0.00'} ${payment['currency'] ?? 'EGP'}", style: const TextStyle(fontWeight: FontWeight.w800))),
                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                        if (canManage && payment['status'] == 'pending' && payment['invoice_id'] == null)
                          PopupMenuButton<String>(
                            tooltip: codexText(context, 'إدارة الدفعة'),
                            onSelected: (value) => _setPaymentStatus(payment, value),
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'paid', child: Text(codexText(context, 'تأكيد التحصيل'))),
                              PopupMenuItem(value: 'void', child: Text(codexText(context, 'إلغاء الدفعة'))),
                            ],
                          ),
                        if (canRequestReversal && payment['status'] == 'paid' &&
                            payment['invoice_id'] == null && payment['project_id'] != null)
                          IconButton(
                            tooltip: codexText(context, 'طلب عكس الدفعة'),
                            onPressed: () => _requestProjectPaymentReversal(payment, data.reversals),
                            icon: const Icon(Icons.undo_rounded),
                          ),
                      ])),
                    ])).toList(),
                  ),
                )
              else
                for (final payment in data.payments.take(8))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.receipt_outlined),
                    title: Text(clientNames[payment['client_id']] ?? projectNames[payment['project_id']] ?? codexText(context, 'دفعة مشروع')),
                    subtitle: Text("${codexText(context, _paymentType(payment['payment_type']))} • ${codexText(context, payment['status'] == 'paid' ? 'مدفوعة' : payment['status'] == 'void' ? 'ملغاة' : 'معلقة')}"),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("${(payment['amount'] as num?)?.toStringAsFixed(2) ?? '0.00'} ${payment['currency'] ?? 'EGP'}", style: const TextStyle(fontWeight: FontWeight.w800)),
                        if (canManage && payment['status'] == 'pending' && payment['invoice_id'] == null)
                          PopupMenuButton<String>(
                            tooltip: codexText(context, 'إدارة الدفعة'),
                            onSelected: (value) => _setPaymentStatus(payment, value),
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'paid', child: Text(codexText(context, 'تأكيد التحصيل'))),
                              PopupMenuItem(value: 'void', child: Text(codexText(context, 'إلغاء الدفعة'))),
                            ],
                          ),
                        if (canRequestReversal && payment['status'] == 'paid' &&
                            payment['invoice_id'] == null && payment['project_id'] != null)
                          IconButton(
                            tooltip: codexText(context, 'طلب عكس الدفعة'),
                            onPressed: () => _requestProjectPaymentReversal(payment, data.reversals),
                            icon: const Icon(Icons.undo_rounded),
                          ),
                      ],
                    ),
                  ),
              Divider(height: 26),
              Text(codexText(context, 'طلبات عكس الدفعات'), style: TextStyle(fontWeight: FontWeight.w800)),
              if (data.reversals.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(codexText(context, 'لا توجد طلبات عكس مسجلة.')),
                ),
              for (final reversal in data.reversals.take(10))
                Builder(builder: (context) {
                  Map<String, dynamic>? payment;
                  for (final row in data.payments) {
                    if (row['id'] == reversal['payment_id']) {
                      payment = row;
                      break;
                    }
                  }
                  final projectId = reversal['project_id']?.toString() ?? payment?['project_id']?.toString();
                  final isProject = reversal['invoice_id'] == null && projectId != null;
                  final status = reversal['status']?.toString() ?? 'pending';
                  final canReview = canManage && status == 'pending' &&
                      reversal['requested_by_uid'] !=
                          ref.read(supabaseClientProvider)?.auth.currentUser?.id;
                  final label = isProject
                      ? projectNames[projectId] ?? codexText(context, 'دفعة مشروع')
                      : codexText(context, 'دفعة فاتورة');
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      status == 'completed'
                          ? Icons.check_circle_outline
                          : status == 'rejected'
                              ? Icons.cancel_outlined
                              : Icons.pending_actions_outlined,
                    ),
                    title: Text('$label • ${_money((reversal['amount'] as num?)?.toDouble(), reversal['currency']?.toString())}'),
                    subtitle: Text(
                      '${reversal['reason'] ?? ''} • ${codexText(context, status == 'completed' ? 'معتمد' : status == 'rejected' ? 'مرفوض' : 'بانتظار المراجعة')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: canReview
                        ? Wrap(
                            spacing: 2,
                            children: [
                              IconButton(
                                tooltip: codexText(context, 'اعتماد'),
                                onPressed: () => _reviewPaymentReversal(reversal, 'approved'),
                                icon: const Icon(Icons.check_rounded),
                              ),
                              IconButton(
                                tooltip: codexText(context, 'رفض'),
                                onPressed: () => _reviewPaymentReversal(reversal, 'rejected'),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          )
                        : null,
                  );
                }),
              Divider(height: 26),
              Text(codexText(context, 'آخر المصروفات التشغيلية'), style: TextStyle(fontWeight: FontWeight.w800)),
              if (data.expenses.isEmpty) Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text(codexText(context, 'لا توجد مصروفات مسجلة بعد.'))),
              if (MediaQuery.sizeOf(context).width >= 1000)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [
                      DataColumn(label: Text(codexText(context, 'المصروف'))),
                      DataColumn(label: Text(codexText(context, 'التصنيف'))),
                      DataColumn(label: Text(codexText(context, 'المشروع'))),
                      DataColumn(label: Text(codexText(context, 'التاريخ'))),
                      DataColumn(label: Text(codexText(context, 'المبلغ'))),
                      DataColumn(label: Text(codexText(context, 'الإجراءات'))),
                    ],
                    rows: data.expenses.take(8).map((expense) => DataRow(cells: [
                      DataCell(SizedBox(width: 170, child: Text(
                        expense['title'] as String? ?? codexText(context, 'مصروف'),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                      ))),
                      DataCell(Text(codexText(context, _expenseCategory(expense['category'])))),
                      DataCell(SizedBox(width: 150, child: Text(
                        expense['project_id'] == null ? codexText(context, 'مصروف عام') : projectNames[expense['project_id']] ?? codexText(context, 'مشروع مرتبط'),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                      ))),
                      DataCell(Text(expense['expense_date']?.toString() ?? '—')),
                      DataCell(Text("${(expense['amount'] as num?)?.toStringAsFixed(2) ?? '0.00'} ${expense['currency'] ?? 'EGP'}", style: const TextStyle(fontWeight: FontWeight.w800))),
                      DataCell(canManage ? IconButton(
                        tooltip: codexText(context, 'تعديل المصروف'),
                        onPressed: () => _editExpense(expense, data.projects),
                        icon: const Icon(Icons.edit_outlined, size: 19),
                      ) : const SizedBox.shrink()),
                    ])).toList(),
                  ),
                )
              else
                for (final expense in data.expenses.take(8))
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.money_off_csred_outlined),
                    title: Text(expense['title'] as String? ?? codexText(context, 'مصروف')),
                    subtitle: Text("${codexText(context, _expenseCategory(expense['category']))} • ${expense['expense_date']} • ${expense['project_id'] == null ? codexText(context, 'مصروف عام') : projectNames[expense['project_id']] ?? codexText(context, 'مشروع مرتبط')}"),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text("${(expense['amount'] as num?)?.toStringAsFixed(2) ?? '0.00'} ${expense['currency'] ?? 'EGP'}", style: const TextStyle(fontWeight: FontWeight.w800)),
                        if (canManage) IconButton(
                          tooltip: codexText(context, 'تعديل المصروف'),
                          onPressed: () => _editExpense(expense, data.projects),
                          icon: const Icon(Icons.edit_outlined, size: 19),
                        ),
                      ],
                    ),
                  ),
            ]),
          ),
        );
      },
    );
  }
}

class _FinanceSnapshot {
  const _FinanceSnapshot({
    required this.payments,
    required this.expenses,
    required this.clients,
    required this.projects,
    required this.reversals,
    required this.summary,
  });
  final List<Map<String, dynamic>> payments;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> clients;
  final List<Map<String, dynamic>> projects;
  final List<Map<String, dynamic>> reversals;
  final List<Map<String, dynamic>> summary;
}

class ProjectFinancialsPanel extends ConsumerStatefulWidget {
  const ProjectFinancialsPanel({super.key});
  @override
  ConsumerState<ProjectFinancialsPanel> createState() => _ProjectFinancialsPanelState();
}

class _ProjectFinancialsPanelState extends ConsumerState<ProjectFinancialsPanel> {
  late Future<List<Map<String, dynamic>>> _future;
  @override
  void initState() { super.initState(); _future = _load(); }

  Future<List<Map<String, dynamic>>> _load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('تعذر الاتصال بالخدمة');
    final projects = await client.from('projects').select('id,name').order('created_at', ascending: false);
    final results = await Future.wait([
      client.from('project_financials').select('id,project_id,contract_amount,estimated_cost,actual_cost,currency,payment_terms,notes'),
      client.from('operational_expenses').select('project_id,amount,currency').not('project_id', 'is', null),
    ]);
    final finance = results[0] as List;
    final expenseRows = results[1] as List;
    final byProject = {for (final row in finance) row['project_id'] as String: Map<String, dynamic>.from(row)};
    final expensesByProject = <String, Map<String, double>>{};
    for (final row in expenseRows) {
      final projectId = row['project_id']?.toString();
      if (projectId == null) continue;
      final currency = (row['currency']?.toString() ?? 'EGP').toUpperCase();
      final amount = (row['amount'] as num?)?.toDouble() ?? 0;
      final totals = expensesByProject.putIfAbsent(projectId, () => <String, double>{});
      totals[currency] = (totals[currency] ?? 0) + amount;
    }
    return projects.map((row) => <String, dynamic>{
      ...Map<String, dynamic>.from(row),
      'financial': byProject[row['id']],
      'allocated_expenses': expensesByProject[row['id']] ?? <String, double>{},
    }).toList();
  }

  Future<void> _edit(Map<String, dynamic> project) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return;
    final current = project['financial'] as Map<String, dynamic>?;
    final data = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _ProjectFinancialDialog(project: project, current: current));
    if (data == null) return;
    try {
      await client.from('project_financials').upsert({
        ...data, 'project_id': project['id'], 'updated_by_uid': uid,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'project_id');
      if (mounted) {
        setState(() => _future = _load());
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم حفظ بيانات تكلفة المشروع.'))));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر حفظ بيانات المشروع. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageFinance) ?? false;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return Card(child: Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())));
        if (snapshot.hasError) return Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(codexText(context, 'تعذر تحميل تكاليف المشروعات الآن. حاول مرة أخرى.'))));
        final projects = snapshot.data ?? [];
        return Card(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(codexText(context, 'تكاليف وربحية المشروعات'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
              IconButton(onPressed: () => setState(() => _future = _load()), icon: const Icon(Icons.refresh), tooltip: codexText(context, 'تحديث')),
            ]),
            if (projects.isEmpty) Text(codexText(context, 'أضف مشروعًا أولًا لتسجيل قيمته وتكلفة تنفيذه.')),
            for (final project in projects)
              Builder(builder: (context) {
                final f = project['financial'] as Map<String, dynamic>?;
                final currency = (f?['currency'] as String? ?? 'EGP').toUpperCase();
                final contract = (f?['contract_amount'] as num?)?.toDouble() ?? 0;
                final estimated = (f?['estimated_cost'] as num?)?.toDouble() ?? 0;
                final manualActual = (f?['actual_cost'] as num?)?.toDouble() ?? 0;
                final allocatedByCurrency = Map<String, double>.from(
                  (project['allocated_expenses'] as Map?)?.map(
                    (key, value) => MapEntry(key.toString(), (value as num).toDouble()),
                  ) ?? <String, double>{},
                );
                final allocatedInProjectCurrency = allocatedByCurrency[currency?.toUpperCase() ?? 'EGP'] ?? 0;
                final actual = manualActual + allocatedInProjectCurrency;
                final otherCurrencyCosts = allocatedByCurrency.entries
                    .where((entry) => entry.key != (currency?.toUpperCase() ?? 'EGP'))
                    .map((entry) => _money(entry.value, entry.key))
                    .join(' • ');
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(project['name'] as String? ?? codexText(context, 'مشروع')),
                  subtitle: Text([
                    if (f == null)
                      codexText(context, 'لم تسجل قيمة عقد أو ميزانية لهذا المشروع')
                    else ...[
                      '${codexText(context, 'قيمة العقد')}: ${_money(contract, currency)}',
                      '${codexText(context, 'التكلفة المتوقعة')}: ${_money(estimated, currency)}',
                      '${codexText(context, 'تكلفة فعلية يدوية غير مفصلة')}: ${_money(manualActual, currency)}',
                    ],
                    '${codexText(context, 'مصروفات مرتبطة بالمشروع')}: ${_money(allocatedInProjectCurrency, currency)}',
                    '${codexText(context, 'التكلفة الفعلية الإجمالية')}: ${_money(actual, currency)}',
                    if (f != null) '${codexText(context, 'الربح/الخسارة التقديري')}: ${_money(contract - actual, currency)}',
                    if (otherCurrencyCosts.isNotEmpty) '${codexText(context, 'مصروفات بعملات أخرى')}: $otherCurrencyCosts',
                  ].join(' • ')),
                  trailing: canManage ? IconButton(onPressed: () => _edit(project), icon: const Icon(Icons.edit_outlined), tooltip: codexText(context, 'تعديل')) : null,
                );
              }),
          ]),
        ));
      },
    );
  }
}

String _paymentType(dynamic value) => switch (value?.toString()) {
  'deposit' => 'مقدم',
  'milestone' => 'دفعة مرحلة',
  'delivery' || 'final' => 'دفعة تسليم',
  'subscription' => 'اشتراك',
  _ => value?.toString() ?? 'غير محدد',
};

String _expenseCategory(dynamic value) => switch (value?.toString()) {
  'software' => 'برامج وأدوات',
  'hosting' => 'استضافة ودومينات',
  'marketing' => 'تسويق',
  'equipment' => 'معدات',
  'transport' => 'انتقالات',
  'office' => 'مكتب',
  'other' => 'أخرى',
  _ => value?.toString() ?? 'غير محدد',
};

String _interval(dynamic value) => switch (value?.toString()) {
  'monthly' => 'شهري',
  'quarterly' => 'ربع سنوي',
  'yearly' => 'سنوي',
  _ => value?.toString() ?? 'غير محدد',
};

String _subscriptionStatus(dynamic status) => switch (status?.toString()) {
  'active' => 'نشط',
  'paused' => 'متوقف مؤقتًا',
  'cancelled' => 'ملغي',
  'expired' => 'منتهي',
  _ => 'غير محدد',
};

class SubscriptionsPanel extends ConsumerStatefulWidget {
  const SubscriptionsPanel({super.key});
  @override
  ConsumerState<SubscriptionsPanel> createState() => _SubscriptionsPanelState();
}

class _SubscriptionsPanelState extends ConsumerState<SubscriptionsPanel> {
  late Future<List<Map<String, dynamic>>> _future;
  @override
  void initState() { super.initState(); _future = _load(); }

  Future<List<Map<String, dynamic>>> _load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('تعذر الاتصال بالخدمة');
    final subscriptions = await _loadFinanceRowsPaged(
      client,
      table: 'client_subscriptions',
      columns: 'id,client_id,service_name,amount,currency,billing_interval,start_date,next_billing_date,end_date,status,notes',
      orderColumn: 'next_billing_date',
    );
    final clientIds = subscriptions
        .map((row) => row['client_id']?.toString())
        .whereType<String>()
        .toSet()
        .toList();
    var clientNames = <String, String>{};
    if (clientIds.isNotEmpty) {
      try {
        const batchSize = 200;
        for (var offset = 0; offset < clientIds.length; offset += batchSize) {
          final batch = clientIds.skip(offset).take(batchSize).toList();
          final clients = await client.from('clients')
              .select('id,full_name')
              .inFilter('id', batch);
          for (final row in clients) {
            clientNames[row['id'].toString()] =
                row['full_name']?.toString() ?? 'عميل';
          }
        }
      } catch (_) {
        // Subscription visibility must not depend on separate client-list access.
      }
    }
    return subscriptions.map((row) => {
      ...row,
      'client_name': clientNames[row['client_id']?.toString()] ?? 'عميل',
    }).toList();
  }

  Future<void> _add() async {
    if (!(ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSubscriptions) ?? false)) return;
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return;
    List<Map<String, dynamic>> clients;
    try {
      clients = await _loadFinanceRowsPaged(
        client, table: 'clients', columns: 'id,full_name', orderColumn: 'full_name',
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر تحميل قائمة العملاء. تحقق من صلاحية عرض العملاء وحاول مرة أخرى.'))),
      );
      return;
    }
    if (!mounted) return;
    final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
    if (!mounted) return;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _SubscriptionDialog(clients: clients, businessDate: businessDate),
    );
    if (data == null) return;
    try {
      await client.from('client_subscriptions').insert({...data, 'created_by_uid': uid});
      if (mounted) {
        setState(() => _future = _load());
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم إضافة الاشتراك.'))));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إضافة الاشتراك. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _edit(Map<String, dynamic> row) async {
    if (!(ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSubscriptions) ?? false)) return;
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final clients = await _loadFinanceRowsPaged(
        client, table: 'clients', columns: 'id,full_name', orderColumn: 'full_name',
      );
      final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      if (!mounted) return;
      final data = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _SubscriptionDialog(
          clients: clients,
          initial: row,
          businessDate: businessDate,
        ),
      );
      if (data == null) return;
      final updated = await client.from('client_subscriptions').update({
        ...data,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', row['id']).select('id').maybeSingle();
      if (updated == null) throw StateError('Subscription was not updated.');
      if (mounted) {
        setState(() => _future = _load());
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم تحديث الاشتراك.'))));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث الاشتراك. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _confirmCancel(Map<String, dynamic> row) async {
    final hasScheduledEnd = row['end_date'] != null;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'إلغاء الاشتراك؟')),
        content: Text(codexText(
          context,
          'اختار طريقة الإلغاء لاشتراك "${row['service_name']}". الإلغاء الفوري يوقف التجديد الآن، أما الإلغاء بنهاية الفترة فيُبقي الخدمة حتى نهاية الفترة الحالية.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(codexText(context, 'رجوع')),
          ),
          if (!hasScheduledEnd)
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogContext, 'period_end'),
              child: Text(codexText(context, 'بنهاية الفترة')),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, 'immediate'),
            child: Text(codexText(context, 'إلغاء فوري')),
          ),
        ],
      ),
    );
    if (choice == 'immediate') {
      await _setStatus(row, 'cancelled');
    } else if (choice == 'period_end') {
      await _scheduleCancelAtPeriodEnd(row);
    }
  }

  Future<void> _scheduleCancelAtPeriodEnd(Map<String, dynamic> row) async {
    if (!(ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSubscriptions) ?? false)) return;
    final nextBillingDate = DateTime.tryParse(row['next_billing_date']?.toString() ?? '');
    final today = await ref.read(attendanceCairoBusinessDateProvider.future);
    if (nextBillingDate == null || !nextBillingDate.isAfter(today)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'موعد التجديد وصل أو فات. حدّث الاشتراك وراجع فاتورة التجديد قبل جدولة الإلغاء.'))),
        );
      }
      return;
    }

    final periodEnd = nextBillingDate.subtract(const Duration(days: 1));
    final existingEnd = DateTime.tryParse(row['end_date']?.toString() ?? '');
    final effectiveEnd = existingEnd != null && existingEnd.isBefore(periodEnd)
        ? existingEnd
        : periodEnd;
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final updated = await client.from('client_subscriptions').update({
        'end_date': effectiveEnd.toIso8601String().substring(0, 10),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', row['id']).select('id').maybeSingle();
      if (updated == null) throw StateError('Subscription cancellation was not scheduled.');
      if (mounted) {
        setState(() => _future = _load());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تم جدولة الإلغاء بنهاية الفترة الحالية.'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر جدولة الإلغاء. راجع الصلاحيات وحالة الاشتراك.'))),
        );
      }
    }
  }

  Future<void> _setStatus(Map<String, dynamic> row, String status) async {
    if (!(ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSubscriptions) ?? false)) return;
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final updated = await client.from('client_subscriptions').update({
        'status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', row['id']).select('id').maybeSingle();
      if (updated == null) throw StateError('Subscription status was not updated.');
      if (mounted) setState(() => _future = _load());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تغيير حالة الاشتراك. تحقق من الصلاحيات والحالة الحالية.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageSubscriptions) ?? false;
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return Card(child: Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())));
        if (snapshot.hasError) return Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(codexText(context, 'تعذر تحميل الاشتراكات الآن. حاول مرة أخرى.'))));
        final rows = snapshot.data ?? [];
        return Card(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(codexText(context, 'اشتراكات وخدمات العملاء'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
              if (canManage) IconButton(onPressed: _add, icon: const Icon(Icons.add_circle_outline), tooltip: codexText(context, 'إضافة اشتراك')),
              IconButton(onPressed: () => setState(() => _future = _load()), icon: const Icon(Icons.refresh), tooltip: codexText(context, 'تحديث')),
            ]),
            Text(codexText(context, 'يتم تجهيز مسودة فاتورة آليًا عند موعد التجديد؛ لا يتم تحصيل أي مبالغ تلقائيًا.'), style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
            const SizedBox(height: 8),
            if (rows.isEmpty) Text(codexText(context, 'لا توجد اشتراكات مسجلة حتى الآن.')),
            for (final row in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.autorenew_rounded),
                title: Text(row['service_name'] as String? ?? codexText(context, 'خدمة متكررة')),
                subtitle: Text("${row['client_name'] ?? 'عميل'} • ${codexText(context, _interval(row['billing_interval']))} • الحالة: ${codexText(context, _subscriptionStatus(row['status']))} • المراجعة القادمة: ${row['next_billing_date']}${row['end_date'] == null ? '' : ' • الانتهاء: ${row['end_date']}'}"),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("${(row['amount'] as num?)?.toStringAsFixed(0) ?? '0'} ${row['currency'] ?? 'EGP'}"),
                    if (canManage) PopupMenuButton<String>(
                      tooltip: codexText(context, 'إدارة الاشتراك'),
                      onSelected: (action) {
                        if (action == 'edit') _edit(row);
                        if (action == 'pause') _setStatus(row, 'paused');
                        if (action == 'resume') _setStatus(row, 'active');
                        if (action == 'cancel') _confirmCancel(row);
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'edit', child: Text(codexText(context, 'تعديل البيانات'))),
                        if (row['status'] == 'active')
                          PopupMenuItem(value: 'pause', child: Text(codexText(context, 'إيقاف مؤقت'))),
                        if (row['status'] == 'paused')
                          PopupMenuItem(value: 'resume', child: Text(codexText(context, 'استئناف'))),
                        if (row['status'] != 'cancelled' && row['status'] != 'expired')
                          PopupMenuItem(value: 'cancel', child: Text(codexText(context, 'إلغاء الاشتراك'))),
                      ],
                    ),
                  ],
                ),
              ),
          ]),
        ));
      },
    );
  }
}

class _PaymentReversalDialog extends StatefulWidget {
  const _PaymentReversalDialog({
    required this.maximumAmount,
    required this.currency,
  });

  final double maximumAmount;
  final String currency;

  @override
  State<_PaymentReversalDialog> createState() => _PaymentReversalDialogState();
}

class _PaymentReversalDialogState extends State<_PaymentReversalDialog> {
  late final TextEditingController _amount;
  final _reason = TextEditingController();
  final _reference = TextEditingController();

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: widget.maximumAmount.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(codexText(context, 'طلب عكس دفعة مشروع')),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 600
              ? MediaQuery.sizeOf(context).width * .75
              : 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    '${codexText(context, 'المتاح للعكس')}: ${widget.maximumAmount.toStringAsFixed(2)} ${widget.currency}',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  codexText(context, 'عكس قيد مالي داخل CODEX فقط؛ لا ينفذ تحويلًا أو استردادًا خارجيًا للأموال.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: codexText(context, 'مبلغ العكس')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _reason,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: codexText(context, 'سبب العكس')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _reference,
                  decoration: InputDecoration(labelText: codexText(context, 'مرجع العملية (اختياري)')),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () {
              final raw = _amount.text.trim();
              final amount = double.tryParse(raw);
              final parts = raw.split('.');
              final precisionValid = parts.length <= 2 &&
                  (parts.length == 1 || parts[1].length <= 2);
              final reason = _reason.text.trim();
              if (amount == null ||
                  amount <= 0 ||
                  amount > widget.maximumAmount ||
                  !precisionValid ||
                  reason.length < 3 ||
                  reason.length > 1000) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(codexText(
                    context,
                    'راجع المبلغ وسبب العكس. المبلغ يجب ألا يتجاوز المتاح وبحد أقصى منزلتين عشريتين.',
                  ))),
                );
                return;
              }
              Navigator.pop(context, {
                'amount': amount,
                'reason': reason,
                'reference': _reference.text.trim().isEmpty
                    ? null
                    : _reference.text.trim(),
              });
            },
            child: Text(codexText(context, 'إرسال للمراجعة')),
          ),
        ],
      );
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.clients, required this.projects});
  final List<Map<String, dynamic>> clients;
  final List<Map<String, dynamic>> projects;
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _amount = TextEditingController();
  final _milestone = TextEditingController();
  final _due = TextEditingController();
  final _notes = TextEditingController();
  String? _clientId;
  String? _projectId;
  String _type = 'deposit';
  String _status = 'pending';
  String _method = 'instapay';
  String _currency = 'EGP';
  @override
  void dispose() { _amount.dispose(); _milestone.dispose(); _due.dispose(); _notes.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: AlertDialog(
    title: Text(codexText(context, 'تسجيل دفعة عميل')),
    content: SizedBox(width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .70 : 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: codexText(context, 'المبلغ'))),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _currency, decoration: InputDecoration(labelText: codexText(context, 'العملة')), items: [
        DropdownMenuItem(value: 'EGP', child: Text(codexText(context, 'EGP — جنيه مصري'))),
        DropdownMenuItem(value: 'USD', child: Text(codexText(context, 'USD — دولار أمريكي'))),
        DropdownMenuItem(value: 'SAR', child: Text(codexText(context, 'SAR — ريال سعودي'))),
      ], onChanged: (v) => setState(() => _currency = v ?? 'EGP')),
      const SizedBox(height: 10),
      DropdownButtonFormField<String?>(value: _clientId, decoration: InputDecoration(labelText: codexText(context, 'العميل (اختياري)')), items: [
        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'بدون عميل'))),
        for (final c in widget.clients) DropdownMenuItem<String?>(value: c['id'] as String, child: Text(c['full_name'] as String? ?? codexText(context, 'عميل'))),
      ], onChanged: (v) => setState(() => _clientId = v)),
      const SizedBox(height: 10),
      DropdownButtonFormField<String?>(value: _projectId, decoration: InputDecoration(labelText: codexText(context, 'المشروع (اختياري)')), items: [
        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'بدون مشروع'))),
        for (final p in widget.projects) DropdownMenuItem<String?>(value: p['id'] as String, child: Text(p['name'] as String? ?? codexText(context, 'مشروع'))),
      ], onChanged: (v) => setState(() => _projectId = v)),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _type, decoration: InputDecoration(labelText: codexText(context, 'نوع الدفعة')), items: [
        DropdownMenuItem(value: 'deposit', child: Text(codexText(context, 'مقدم'))),
        DropdownMenuItem(value: 'milestone', child: Text(codexText(context, 'دفعة مرحلة'))),
        DropdownMenuItem(value: 'final', child: Text(codexText(context, 'دفعة تسليم'))),
        DropdownMenuItem(value: 'subscription', child: Text(codexText(context, 'اشتراك'))),
        DropdownMenuItem(value: 'other', child: Text(codexText(context, 'أخرى'))),
      ], onChanged: (v) => setState(() => _type = v ?? 'deposit')),
      if (_type == 'milestone') ...[
        const SizedBox(height: 10),
        TextField(controller: _milestone, decoration: InputDecoration(labelText: codexText(context, 'اسم المرحلة'))),
      ],
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _status, decoration: InputDecoration(labelText: codexText(context, 'الحالة')), items: [
        DropdownMenuItem(value: 'pending', child: Text(codexText(context, 'معلقة'))),
        DropdownMenuItem(value: 'paid', child: Text(codexText(context, 'مدفوعة'))),

      ], onChanged: (v) => setState(() => _status = v ?? 'pending')),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _method, decoration: InputDecoration(labelText: codexText(context, 'طريقة الدفع')), items: [
        DropdownMenuItem(value: 'instapay', child: Text(codexText(context, 'InstaPay'))),
        DropdownMenuItem(value: 'bank_transfer', child: Text(codexText(context, 'تحويل بنكي'))),
        DropdownMenuItem(value: 'cash', child: Text(codexText(context, 'نقدًا'))),
        DropdownMenuItem(value: 'card', child: Text(codexText(context, 'بطاقة'))),
        DropdownMenuItem(value: 'other', child: Text(codexText(context, 'أخرى'))),
      ], onChanged: (v) => setState(() => _method = v ?? 'instapay')),
      const SizedBox(height: 10),
      TextField(controller: _due, decoration: InputDecoration(labelText: codexText(context, 'تاريخ الاستحقاق YYYY-MM-DD'))),
      const SizedBox(height: 10),
      TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات'))),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
      FilledButton(onPressed: () {
        final amountText = _amount.text.trim();
        final amount = double.tryParse(amountText);
        final amountParts = amountText.split('.');
        final validPrecision = amountParts.length <= 2 &&
            (amountParts.length == 1 || amountParts[1].length <= 2);
        final due = _due.text.trim();
        if (amount == null || amount <= 0 || !validPrecision ||
            (_clientId == null && _projectId == null) ||
            (_type == 'milestone' && _milestone.text.trim().isEmpty) ||
            (due.isNotEmpty && DateTime.tryParse(due) == null)) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'أدخل مبلغًا صحيحًا حتى منزلتين عشريتين، واختر عميلًا أو مشروعًا، واكتب اسم المرحلة إذا كانت دفعة مرحلة.'))));
          return;
        }
        Navigator.pop(context, {
          'client_id': _clientId, 'project_id': _projectId, 'amount': amount, 'currency': _currency,
          'payment_type': _type, 'milestone_name': _milestone.text.trim().isEmpty ? null : _milestone.text.trim(),
          'status': _status, 'due_date': due.isEmpty ? null : due,
          'paid_at': _status == 'paid' ? DateTime.now().toUtc().toIso8601String() : null,
          'payment_method': _method, 'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        });
      }, child: Text(codexText(context, 'حفظ الدفعة'))),
    ],
  ));
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog({required this.projects, this.initial});
  final List<Map<String, dynamic>> projects;
  final Map<String, dynamic>? initial;
  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}
class _ExpenseDialogState extends State<_ExpenseDialog> {
  late final TextEditingController _title;
  late final TextEditingController _amount;
  late final TextEditingController _date;
  late final TextEditingController _notes;
  String _category = 'hosting';
  String _method = 'instapay';
  String _currency = 'EGP';
  String _projectId = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _title = TextEditingController(text: initial?['title']?.toString() ?? '');
    _amount = TextEditingController(text: initial?['amount']?.toString() ?? '');
    _date = TextEditingController(text: initial?['expense_date']?.toString() ??
        DateTime.now().toIso8601String().substring(0, 10));
    _notes = TextEditingController(text: initial?['notes']?.toString() ?? '');
    _category = initial?['category']?.toString() ?? 'hosting';
    _method = initial?['payment_method']?.toString() ?? 'instapay';
    _currency = initial?['currency']?.toString() ?? 'EGP';
    _projectId = initial?['project_id']?.toString() ?? '';
  }

  @override
  void dispose() { _title.dispose(); _amount.dispose(); _date.dispose(); _notes.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: AlertDialog(
    title: Text(codexText(context, widget.initial == null ? 'تسجيل مصروف تشغيلي' : 'تعديل مصروف تشغيلي')),
    content: SizedBox(width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .70 : 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _title, decoration: InputDecoration(labelText: codexText(context, 'وصف المصروف'))),
      const SizedBox(height: 10),
      TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: codexText(context, 'المبلغ'))),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        value: _projectId,
        decoration: InputDecoration(labelText: codexText(context, 'المشروع المرتبط (اختياري)')),
        items: [
          DropdownMenuItem(value: '', child: Text(codexText(context, 'مصروف عام / غير مرتبط بمشروع'))),
          if (_projectId.isNotEmpty && !widget.projects.any((p) => p['id']?.toString() == _projectId))
            DropdownMenuItem(value: _projectId, child: Text(codexText(context, 'مشروع مرتبط غير ظاهر في القائمة'))),
          for (final project in widget.projects)
            DropdownMenuItem(value: project['id'].toString(), child: Text(project['name']?.toString() ?? codexText(context, 'مشروع'))),
        ],
        onChanged: (value) => setState(() => _projectId = value ?? ''),
      ),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _currency, decoration: InputDecoration(labelText: codexText(context, 'العملة')), items: [
        DropdownMenuItem(value: 'EGP', child: Text(codexText(context, 'EGP — جنيه مصري'))),
        DropdownMenuItem(value: 'USD', child: Text(codexText(context, 'USD — دولار أمريكي'))),
        DropdownMenuItem(value: 'SAR', child: Text(codexText(context, 'SAR — ريال سعودي'))),
      ], onChanged: (v) => setState(() => _currency = v ?? 'EGP')),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _category, decoration: InputDecoration(labelText: codexText(context, 'التصنيف')), items: [
        DropdownMenuItem(value: 'software', child: Text(codexText(context, 'برامج وأدوات'))),
        DropdownMenuItem(value: 'hosting', child: Text(codexText(context, 'استضافة ودومينات'))),
        DropdownMenuItem(value: 'marketing', child: Text(codexText(context, 'تسويق'))),
        DropdownMenuItem(value: 'equipment', child: Text(codexText(context, 'معدات'))),
        DropdownMenuItem(value: 'transport', child: Text(codexText(context, 'انتقالات'))),
        DropdownMenuItem(value: 'office', child: Text(codexText(context, 'مكتب'))),
        DropdownMenuItem(value: 'other', child: Text(codexText(context, 'أخرى'))),
      ], onChanged: (v) => setState(() => _category = v ?? 'other')),
      const SizedBox(height: 10),
      TextField(controller: _date, decoration: InputDecoration(labelText: codexText(context, 'التاريخ YYYY-MM-DD'))),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _method, decoration: InputDecoration(labelText: codexText(context, 'طريقة الدفع')), items: [
        DropdownMenuItem(value: 'instapay', child: Text(codexText(context, 'InstaPay'))),
        DropdownMenuItem(value: 'bank_transfer', child: Text(codexText(context, 'تحويل بنكي'))),
        DropdownMenuItem(value: 'cash', child: Text(codexText(context, 'نقدًا'))),
        DropdownMenuItem(value: 'card', child: Text(codexText(context, 'بطاقة'))),
        DropdownMenuItem(value: 'other', child: Text(codexText(context, 'أخرى'))),
      ], onChanged: (v) => setState(() => _method = v ?? 'other')),
      const SizedBox(height: 10),
      TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات'))),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
      FilledButton(onPressed: () {
        final amount = double.tryParse(_amount.text.trim());
        if (_title.text.trim().isEmpty || amount == null || amount <= 0 || DateTime.tryParse(_date.text.trim()) == null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'راجع الوصف والمبلغ والتاريخ.'))));
          return;
        }
        Navigator.pop(context, {
          'title': _title.text.trim(), 'category': _category, 'amount': amount, 'currency': _currency,
          'expense_date': _date.text.trim(), 'payment_method': _method,
          'project_id': _projectId.isEmpty ? null : _projectId,
          'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        });
      }, child: Text(codexText(context, widget.initial == null ? 'حفظ المصروف' : 'حفظ التعديلات'))),
    ],
  ));
}

class _ProjectFinancialDialog extends StatefulWidget {
  const _ProjectFinancialDialog({required this.project, required this.current});
  final Map<String, dynamic> project;
  final Map<String, dynamic>? current;
  @override
  State<_ProjectFinancialDialog> createState() => _ProjectFinancialDialogState();
}
class _ProjectFinancialDialogState extends State<_ProjectFinancialDialog> {
  late final TextEditingController _contract;
  late final TextEditingController _estimated;
  late final TextEditingController _actual;
  late final TextEditingController _terms;
  late final TextEditingController _notes;
  String _currency = 'EGP';
  @override
  void initState() {
    super.initState();
    _contract = TextEditingController(text: (widget.current?['contract_amount'] ?? 0).toString());
    _estimated = TextEditingController(text: (widget.current?['estimated_cost'] ?? 0).toString());
    _actual = TextEditingController(text: (widget.current?['actual_cost'] ?? 0).toString());
    _terms = TextEditingController(text: widget.current?['payment_terms'] as String? ?? '');
    _notes = TextEditingController(text: widget.current?['notes'] as String? ?? '');
    _currency = (widget.current?['currency'] as String? ?? 'EGP').toUpperCase();
  }
  @override
  void dispose() { _contract.dispose(); _estimated.dispose(); _actual.dispose(); _terms.dispose(); _notes.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: AlertDialog(
    title: Text(codexText(context, 'تكلفة وربحية ${widget.project['name']}')),
    content: SizedBox(width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .70 : 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _contract, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: codexText(context, 'قيمة العقد'))),
      const SizedBox(height: 10),
      TextField(controller: _estimated, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: codexText(context, 'التكلفة المتوقعة'))),
      const SizedBox(height: 10),
      TextField(controller: _actual, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: codexText(context, 'تكلفة فعلية يدوية غير مفصلة'))),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _currency, decoration: InputDecoration(labelText: codexText(context, 'العملة')), items: [
        DropdownMenuItem(value: 'EGP', child: Text(codexText(context, 'EGP — جنيه مصري'))),
        DropdownMenuItem(value: 'USD', child: Text(codexText(context, 'USD — دولار أمريكي'))),
        DropdownMenuItem(value: 'SAR', child: Text(codexText(context, 'SAR — ريال سعودي'))),
      ], onChanged: (v) => setState(() => _currency = v ?? 'EGP')),
      const SizedBox(height: 10),
      TextField(controller: _terms, decoration: InputDecoration(labelText: codexText(context, 'اتفاق التحصيل (مقدم / مراحل / تسليم)'))),
      const SizedBox(height: 10),
      TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات'))),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
      FilledButton(onPressed: () {
        final contract = double.tryParse(_contract.text.trim());
        final estimated = double.tryParse(_estimated.text.trim());
        final actual = double.tryParse(_actual.text.trim());
        if (contract == null || estimated == null || actual == null || contract < 0 || estimated < 0 || actual < 0) return;
        Navigator.pop(context, {
          'contract_amount': contract, 'estimated_cost': estimated, 'actual_cost': actual,
          'currency': _currency, 'payment_terms': _terms.text.trim().isEmpty ? null : _terms.text.trim(),
          'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        });
      }, child: Text(codexText(context, 'حفظ'))),
    ],
  ));
}

class _SubscriptionDialog extends StatefulWidget {
  const _SubscriptionDialog({required this.clients, required this.businessDate, this.initial});
  final List<Map<String, dynamic>> clients;
  final DateTime businessDate;
  final Map<String, dynamic>? initial;
  @override
  State<_SubscriptionDialog> createState() => _SubscriptionDialogState();
}
class _SubscriptionDialogState extends State<_SubscriptionDialog> {
  late final TextEditingController _service;
  late final TextEditingController _amount;
  late final TextEditingController _nextDate;
  late final TextEditingController _endDate;
  String? _clientId;
  String _interval = 'monthly';
  String _currency = 'EGP';
  bool _nextDateEdited = false;
  late final TextEditingController _notes;

  String _nextBillingDate(DateTime anchor, String interval) {
    final months = switch (interval) {
      'quarterly' => 3,
      'yearly' => 12,
      _ => 1,
    };
    final monthIndex = anchor.year * 12 + anchor.month - 1 + months;
    final year = monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = anchor.day.clamp(1, lastDay).toInt();
    return DateTime(year, month, day).toIso8601String().substring(0, 10);
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _interval = initial?['billing_interval']?.toString() ?? 'monthly';
    final startDate = DateTime.tryParse(initial?['start_date']?.toString() ?? '') ?? widget.businessDate;
    _service = TextEditingController(text: initial?['service_name']?.toString() ?? '');
    _amount = TextEditingController(text: (initial?['amount'] ?? '').toString());
    _nextDate = TextEditingController(
      text: initial?['next_billing_date']?.toString() ?? _nextBillingDate(startDate, _interval),
    );
    _endDate = TextEditingController(text: initial?['end_date']?.toString() ?? '');
    _notes = TextEditingController(text: initial?['notes']?.toString() ?? '');
    final availableClientIds = widget.clients.map((client) => client['id']?.toString()).toSet();
    final initialClientId = initial?['client_id']?.toString();
    _clientId = availableClientIds.contains(initialClientId) ? initialClientId : null;
    const supportedCurrencies = {'EGP', 'USD', 'SAR'};
    final initialCurrency = initial?['currency']?.toString() ?? 'EGP';
    _currency = supportedCurrencies.contains(initialCurrency) ? initialCurrency : 'EGP';
  }

  @override
  void dispose() { _service.dispose(); _amount.dispose(); _nextDate.dispose(); _endDate.dispose(); _notes.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: AlertDialog(
    title: Text(codexText(context, widget.initial == null ? 'إضافة اشتراك خدمة' : 'تعديل اشتراك خدمة')),
    content: SizedBox(width: MediaQuery.sizeOf(context).width < 600 ? MediaQuery.sizeOf(context).width * .70 : 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButtonFormField<String?>(value: _clientId, decoration: InputDecoration(labelText: codexText(context, 'العميل')), items: [
        for (final c in widget.clients) DropdownMenuItem<String?>(value: c['id'] as String, child: Text(c['full_name'] as String? ?? codexText(context, 'عميل'))),
      ], onChanged: (v) => setState(() => _clientId = v)),
      const SizedBox(height: 10),
      TextField(controller: _service, decoration: InputDecoration(labelText: codexText(context, 'اسم الخدمة'))),
      const SizedBox(height: 10),
      TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: codexText(context, 'قيمة الاشتراك'))),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _currency, decoration: InputDecoration(labelText: codexText(context, 'العملة')), items: [
        DropdownMenuItem(value: 'EGP', child: Text(codexText(context, 'EGP — جنيه مصري'))),
        DropdownMenuItem(value: 'USD', child: Text(codexText(context, 'USD — دولار أمريكي'))),
        DropdownMenuItem(value: 'SAR', child: Text(codexText(context, 'SAR — ريال سعودي'))),
      ], onChanged: (v) => setState(() => _currency = v ?? 'EGP')),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: _interval, decoration: InputDecoration(labelText: codexText(context, 'دورية التحصيل')), items: [
        DropdownMenuItem(value: 'monthly', child: Text(codexText(context, 'شهري'))),
        DropdownMenuItem(value: 'quarterly', child: Text(codexText(context, 'ربع سنوي'))),
        DropdownMenuItem(value: 'yearly', child: Text(codexText(context, 'سنوي'))),
      ], onChanged: (v) => setState(() {
        _interval = v ?? 'monthly';
        if (widget.initial == null && !_nextDateEdited) {
          _nextDate.text = _nextBillingDate(widget.businessDate, _interval);
        }
      })),
      const SizedBox(height: 10),
      TextField(
        controller: _nextDate,
        onChanged: (_) => _nextDateEdited = true,
        decoration: InputDecoration(labelText: codexText(context, 'موعد المراجعة القادمة YYYY-MM-DD')),
      ),
      const SizedBox(height: 10),
      TextField(controller: _endDate, decoration: InputDecoration(labelText: codexText(context, 'تاريخ انتهاء الاشتراك (اختياري) YYYY-MM-DD'))),
      const SizedBox(height: 10),
      TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات'))),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
      FilledButton(onPressed: () {
        final amount = double.tryParse(_amount.text.trim());
        final endDateText = _endDate.text.trim();
        final startDate = DateTime.tryParse(widget.initial?['start_date']?.toString() ?? '') ?? widget.businessDate;
        final nextBillingDate = DateTime.tryParse(_nextDate.text.trim());
        final endDate = endDateText.isEmpty ? null : DateTime.tryParse(endDateText);
        String dateKey(DateTime value) => value.toIso8601String().substring(0, 10);
        final validNextDate = nextBillingDate != null && dateKey(nextBillingDate) == _nextDate.text.trim() && !nextBillingDate.isBefore(startDate);
        final validEndDate = endDateText.isEmpty || (endDate != null && dateKey(endDate) == endDateText && !endDate.isBefore(startDate));
        if (_clientId == null || _service.text.trim().isEmpty || amount == null || !amount.isFinite || amount <= 0 || !validNextDate || !validEndDate) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'راجع قيمة الاشتراك وتواريخ البداية والتجديد والانتهاء.'))));
          return;
        }
        Navigator.pop(context, {
          'client_id': _clientId, 'service_name': _service.text.trim(), 'amount': amount, 'currency': _currency,
          'billing_interval': _interval,
          'start_date': widget.initial?['start_date'] ?? dateKey(widget.businessDate),
          'next_billing_date': _nextDate.text.trim(),
          'end_date': endDateText.isEmpty ? null : endDateText,
          'status': widget.initial?['status'] ?? 'active',
          'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        });
      }, child: Text(codexText(context, widget.initial == null ? 'حفظ الاشتراك' : 'حفظ التعديلات'))),
    ],
  ));
}

class _FinanceMetric extends StatelessWidget {
  const _FinanceMetric({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Container(
      width: 176,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(15), border: Border.all(color: theme.dividerColor.withOpacity(.7))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withOpacity(.09), borderRadius: BorderRadius.circular(11)), child: Icon(icon, color: color, size: 19)),
        const SizedBox(height: 11),
        Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, height: 1.25)),
        const SizedBox(height: 5),
        Text(codexText(context, label), maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.35)),
      ]),
    );
  }
}
