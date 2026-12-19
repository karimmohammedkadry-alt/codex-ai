import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../../core/widgets/codex_page_header.dart';

extension _LeaveFirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}

final employeeLeaveTypesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  final rows = await client.from('employee_leave_types')
      .select('code,name,is_paid,requires_balance')
      .eq('is_active', true).order('name');
  return rows.map((row) => Map<String, dynamic>.from(row)).toList();
});

final employeeLeaveRequestsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  final rows = await client.from('employee_leave_requests')
      .select('id,employee_uid,leave_type_code,start_date,end_date,requested_days,reason,status,review_note,reviewed_at,created_at')
      .order('created_at', ascending: false).limit(150);
  return rows.map((row) => Map<String, dynamic>.from(row)).toList();
});

final employeeLeaveBalancesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  final rows = await client.from('employee_leave_balances')
      .select('id,employee_uid,leave_type_code,period_start,period_end,entitled_days,used_days,notes')
      .order('period_start', ascending: false).limit(200);
  return rows.map((row) => Map<String, dynamic>.from(row)).toList();
});

final employeeLeaveUsersProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  final policy = await ref.watch(accessPolicyProvider.future);
  if (!policy.allows(CodexPermission.viewAllLeave) && !policy.allows(CodexPermission.manageLeave)) return [];
  final rows = await client.from('app_users')
      .select('firebase_uid,full_name').eq('is_active', true).order('full_name');
  return rows.map((row) => Map<String, dynamic>.from(row)).toList();
});

class EmployeeLeavePage extends ConsumerWidget {
  const EmployeeLeavePage({super.key});

  String _date(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '—';
    return '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
  }

  String _status(String value) => switch (value) {
    'approved' => 'مقبول',
    'rejected' => 'مرفوض',
    'cancelled' => 'ملغي',
    _ => 'قيد المراجعة',
  };

  Color _statusColor(BuildContext context, String value) => switch (value) {
    'approved' => Colors.green,
    'rejected' => Theme.of(context).colorScheme.error,
    'cancelled' => Theme.of(context).colorScheme.outline,
    _ => Colors.orange,
  };

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(employeeLeaveTypesProvider);
    ref.invalidate(employeeLeaveRequestsProvider);
    ref.invalidate(employeeLeaveBalancesProvider);
    ref.invalidate(employeeLeaveUsersProvider);
    await Future.wait([
      ref.read(employeeLeaveTypesProvider.future),
      ref.read(employeeLeaveRequestsProvider.future),
      ref.read(employeeLeaveBalancesProvider.future),
    ]);
  }

  Future<void> _requestLeave(BuildContext context, WidgetRef ref, List<Map<String, dynamic>> types) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null || types.isEmpty) return;
    String typeCode = types.first['code'] as String;
    DateTime start = DateTime.now().add(const Duration(days: 1));
    DateTime end = start;
    final reason = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('طلب إجازة جديدة'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: typeCode,
            decoration: const InputDecoration(labelText: 'نوع الإجازة'),
            items: types.map((type) => DropdownMenuItem(
              value: type['code'] as String,
              child: Text(type['name'] as String),
            )).toList(),
            onChanged: (value) { if (value != null) setDialogState(() => typeCode = value); },
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('من تاريخ'),
            subtitle: Text(_date(start.toIso8601String())),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: () async {
              final value = await showDatePicker(context: context, initialDate: start, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
              if (value != null) setDialogState(() { start = value; if (end.isBefore(start)) end = start; });
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('إلى تاريخ'),
            subtitle: Text(_date(end.toIso8601String())),
            trailing: const Icon(Icons.event_outlined),
            onTap: () async {
              final value = await showDatePicker(context: context, initialDate: end.isBefore(start) ? start : end, firstDate: start, lastDate: DateTime.now().add(const Duration(days: 365)));
              if (value != null) setDialogState(() => end = value);
            },
          ),
          TextField(controller: reason, maxLines: 3, decoration: const InputDecoration(labelText: 'سبب الإجازة', alignLabelWithHint: true)),
          const SizedBox(height: 8),
          const Text('عدد أيام العمل يُحسب تلقائيًا حسب جدول شيفتك في CODEX.', style: TextStyle(fontSize: 11, color: Colors.grey)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('إرسال الطلب')),
        ],
      ),
    ));
    if (result != true) { reason.dispose(); return; }
    try {
      await client.from('employee_leave_requests').insert({
        'employee_uid': uid,
        'leave_type_code': typeCode,
        'start_date': _key(start),
        'end_date': _key(end),
        'reason': reason.text.trim(),
      });
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال طلب الإجازة للمراجعة.')));
      await _refresh(ref);
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الطلب: $error')));
    } finally {
      reason.dispose();
    }
  }

  Future<void> _manageBalance(BuildContext context, WidgetRef ref, List<Map<String, dynamic>> types, List<Map<String, dynamic>> users) async {
    final client = ref.read(supabaseClientProvider);
    final actor = client?.auth.currentUser?.id;
    if (client == null || actor == null || types.isEmpty || users.isEmpty) return;
    String employeeUid = users.first['firebase_uid'] as String;
    String typeCode = types.first['code'] as String;
    final days = TextEditingController();
    final note = TextEditingController();
    DateTime start = DateTime(DateTime.now().year, 1, 1);
    DateTime end = DateTime(DateTime.now().year, 12, 31);
    final ok = await showDialog<bool>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('إضافة رصيد إجازات'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(value: employeeUid, decoration: const InputDecoration(labelText: 'الموظف'), items: users.map((u) => DropdownMenuItem(value: u['firebase_uid'] as String, child: Text(u['full_name'] as String? ?? 'موظف'))).toList(), onChanged: (v) { if (v != null) setDialogState(() => employeeUid = v); }),
          DropdownButtonFormField<String>(value: typeCode, decoration: const InputDecoration(labelText: 'نوع الإجازة'), items: types.map((t) => DropdownMenuItem(value: t['code'] as String, child: Text(t['name'] as String))).toList(), onChanged: (v) { if (v != null) setDialogState(() => typeCode = v); }),
          TextField(controller: days, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'عدد الأيام المستحقة')),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
          ListTile(title: const Text('بداية فترة الرصيد'), subtitle: Text(_date(_key(start))), onTap: () async { final v = await showDatePicker(context: context, initialDate: start, firstDate: DateTime(2020), lastDate: DateTime(2100)); if (v != null) setDialogState(() => start = v); }),
          ListTile(title: const Text('نهاية فترة الرصيد'), subtitle: Text(_date(_key(end))), onTap: () async { final v = await showDatePicker(context: context, initialDate: end, firstDate: start, lastDate: DateTime(2100)); if (v != null) setDialogState(() => end = v); }),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حفظ الرصيد'))],
      ),
    ));
    if (ok == true) {
      try {
        final amount = double.parse(days.text.trim());
        if (amount <= 0 || end.isBefore(start)) throw const FormatException('تحقق من عدد الأيام والفترة.');
        await client.from('employee_leave_balances').upsert({
          'employee_uid': employeeUid,
          'leave_type_code': typeCode,
          'period_start': _key(start),
          'period_end': _key(end),
          'entitled_days': amount,
          'notes': note.text.trim().isEmpty ? null : note.text.trim(),
          'created_by_uid': actor,
          'updated_by_uid': actor,
        }, onConflict: 'employee_uid,leave_type_code,period_start');
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ رصيد الإجازات.')));
        await _refresh(ref);
      } catch (error) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ الرصيد: $error')));
      }
    }
    days.dispose();
    note.dispose();
  }

  static String _key(DateTime value) => '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> _review(BuildContext context, WidgetRef ref, String id, String decision) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      await client.rpc('review_employee_leave_request', params: {
        'p_request_id': id,
        'p_decision': decision,
        'p_review_note': null,
      });
      await _refresh(ref);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(decision == 'approved' ? 'تمت الموافقة على الإجازة.' : 'تم رفض الطلب.')));
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الطلب: $error')));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, String id) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      await client.rpc('cancel_employee_leave_request', params: {'p_request_id': id});
      await _refresh(ref);
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إلغاء الطلب: $error')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final types = ref.watch(employeeLeaveTypesProvider);
    final requests = ref.watch(employeeLeaveRequestsProvider);
    final balances = ref.watch(employeeLeaveBalancesProvider);
    final users = ref.watch(employeeLeaveUsersProvider);
    final client = ref.watch(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    final canManage = policy?.allows(CodexPermission.manageLeave) ?? false;
    final canViewAll = policy?.allows(CodexPermission.viewAllLeave) ?? false;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة الإجازات', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if (canManage)
              IconButton(tooltip: 'إضافة رصيد', onPressed: () {
                final t = types.valueOrNull ?? [];
                final u = users.valueOrNull ?? [];
                _manageBalance(context, ref, t, u);
              }, icon: const Icon(Icons.add_card_outlined)),
            IconButton(tooltip: 'تحديث', onPressed: () => _refresh(ref), icon: const Icon(Icons.refresh)),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _requestLeave(context, ref, types.valueOrNull ?? []),
          icon: const Icon(Icons.add),
          label: const Text('طلب إجازة'),
        ),
        body: requests.when(
          loading: () => const CodexLoadingSkeleton(),
          error: (error, _) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر تحميل الإجازات: $error', textAlign: TextAlign.center))),
          data: (items) => RefreshIndicator(
            onRefresh: () => _refresh(ref),
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              const CodexPageHeader(icon: Icons.event_available_outlined, title: 'طلبات الإجازات', subtitle: 'قدّم طلبك وتابع الرصيد وحالة الموافقة.'),
              const SizedBox(height: 12),
              balances.when(
                loading: () => const LinearProgressIndicator(),
                error: (error, _) => Text('تعذر تحميل الأرصدة: $error'),
                data: (rows) {
                  final visible = rows.where((row) => canViewAll || row['employee_uid'] == uid).toList();
                  if (visible.isEmpty) return const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('لا توجد أرصدة إجازات مسجلة حتى الآن.')));
                  return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('أرصدة الإجازات', style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    ...visible.map((row) {
                      final type = (types.valueOrNull ?? []).where((t) => t['code'] == row['leave_type_code']).firstOrNull;
                      final remaining = (row['entitled_days'] as num).toDouble() - (row['used_days'] as num).toDouble();
                      final employee = (users.valueOrNull ?? []).where((u) => u['firebase_uid'] == row['employee_uid']).firstOrNull;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${type?['name'] ?? row['leave_type_code']} • ${canViewAll ? employee?['full_name'] ?? 'موظف' : 'رصيدك'}'),
                        subtitle: Text('المتاح ${remaining.toStringAsFixed(2)} من ${row['entitled_days']} يوم • حتى ${_date(row['period_end'])}'),
                      );
                    }),
                  ])));
                },
              ),
              const SizedBox(height: 16),
              Text(canViewAll ? 'طلبات الفريق' : 'طلباتي', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              if (items.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('لا توجد طلبات إجازة حتى الآن.', textAlign: TextAlign.center))),
              ...items.map((row) {
                final mine = row['employee_uid'] == uid;
                final status = row['status'] as String;
                final type = (types.valueOrNull ?? []).where((t) => t['code'] == row['leave_type_code']).firstOrNull;
                final employee = (users.valueOrNull ?? []).where((u) => u['firebase_uid'] == row['employee_uid']).firstOrNull;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(child: Text('${type?['name'] ?? row['leave_type_code']} • ${canViewAll ? employee?['full_name'] ?? 'موظف' : 'طلب إجازة'}', style: const TextStyle(fontWeight: FontWeight.w900))),
                      Chip(label: Text(_status(status)), labelStyle: TextStyle(color: _statusColor(context, status))),
                    ]),
                    Text('${_date(row['start_date'])} — ${_date(row['end_date'])} • ${row['requested_days']} يوم عمل'),
                    const SizedBox(height: 4),
                    Text(row['reason'] as String),
                    if (row['review_note'] != null) Text('ملاحظة المراجعة: ${row['review_note']}'),
                    if (status == 'pending') Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
                      if (canManage) OutlinedButton.icon(onPressed: () => _review(context, ref, row['id'] as String, 'rejected'), icon: const Icon(Icons.close), label: const Text('رفض')),
                      if (canManage) FilledButton.icon(onPressed: () => _review(context, ref, row['id'] as String, 'approved'), icon: const Icon(Icons.check), label: const Text('موافقة')),
                      if (mine) TextButton.icon(onPressed: () => _cancel(context, ref, row['id'] as String), icon: const Icon(Icons.cancel_outlined), label: const Text('إلغاء الطلب')),
                    ]),
                  ])),
                );
              }),
            ]),
          ),
        ),
      ),
    );
  }
}
