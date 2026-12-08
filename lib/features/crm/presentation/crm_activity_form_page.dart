import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/utils/uuid.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../clients/presentation/clients_providers.dart';
import '../domain/crm_activity.dart';
import 'crm_providers.dart';

class CrmActivityFormPage extends ConsumerStatefulWidget {
  const CrmActivityFormPage({super.key});
  @override
  ConsumerState<CrmActivityFormPage> createState() => _CrmActivityFormPageState();
}

class _CrmActivityFormPageState extends ConsumerState<CrmActivityFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _outcome = TextEditingController();
  String? _clientId;
  CrmActivityType _type = CrmActivityType.call;
  CrmPriority _priority = CrmPriority.medium;
  DateTime? _followUpAt;
  bool _saving = false;

  @override
  void dispose() { _title.dispose(); _description.dispose(); _outcome.dispose(); super.dispose(); }

  Future<void> _pickFollowUp() async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, initialDate: _followUpAt ?? now, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 5));
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_followUpAt ?? now));
    if (time == null) return;
    setState(() => _followUpAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _save() async {
    final currentPolicy = await ref.read(accessPolicyProvider.future);
    if (!currentPolicy.allows(CodexPermission.manageCrm)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ليس لديك صلاحية إضافة أنشطة CRM.')),
      );
      return;
    }
    if (!_formKey.currentState!.validate() || _clientId == null) return;
    setState(() => _saving = true);
    try {
      final clients = await ref.read(clientsProvider.future);
      final client = clients.firstWhere((c) => c.id == _clientId);
      final activity = CrmActivity(
        id: generateUuidV4(), clientId: client.id, clientName: client.name,
        title: _title.text.trim(), description: _description.text.trim(),
        type: _type, createdAt: DateTime.now(), followUpAt: _followUpAt,
        status: CrmFollowUpStatus.pending, priority: _priority,
        outcome: _outcome.text.trim().isEmpty ? null : _outcome.text.trim(),
      );
      await ref.read(crmActionsProvider).save(activity);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ النشاط: $e')));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.manageCrm) != true) {
      return const Scaffold(body: Center(child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('ليس لديك صلاحية إضافة أنشطة CRM.'),
      )));
    }
    final clients = ref.watch(clientsProvider);
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(
      appBar: AppBar(title: const Text('إضافة نشاط CRM')),
      body: ResponsiveContent(maxWidth: 760, child: Form(key: _formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
        clients.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => const Text('تعذر تحميل العملاء. أعد المحاولة بعد التأكد من الاتصال.'),
          data: (items) => DropdownButtonFormField<String>(
            value: _clientId, isExpanded: true,
            decoration: const InputDecoration(labelText: 'العميل *'),
            items: items.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => _clientId = v),
            validator: (v) => v == null ? 'اختر العميل المرتبط بالنشاط' : null,
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<CrmActivityType>(
          value: _type, decoration: const InputDecoration(labelText: 'نوع النشاط'),
          items: CrmActivityType.values.map((v) => DropdownMenuItem(value: v, child: Text(v.typeLabel))).toList(),
          onChanged: (v) { if (v != null) setState(() => _type = v); },
        ),
        const SizedBox(height: 12),
        TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان النشاط *'), validator: (v) => v == null || v.trim().isEmpty ? 'اكتب عنوان النشاط' : null),
        const SizedBox(height: 12),
        TextFormField(controller: _description, maxLines: 3, decoration: const InputDecoration(labelText: 'تفاصيل النشاط')),
        const SizedBox(height: 12),
        TextFormField(controller: _outcome, maxLines: 2, decoration: const InputDecoration(labelText: 'نتيجة التواصل (اختياري)')),
        const SizedBox(height: 12),
        DropdownButtonFormField<CrmPriority>(
          value: _priority, decoration: const InputDecoration(labelText: 'الأولوية'),
          items: CrmPriority.values.map((v) => DropdownMenuItem(value: v, child: Text(v.priorityLabel))).toList(),
          onChanged: (v) { if (v != null) setState(() => _priority = v); },
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _pickFollowUp, icon: const Icon(Icons.event), label: Text(_followUpAt == null ? 'تحديد موعد متابعة (اختياري)' : 'موعد المتابعة: ${_followUpAt!.day}/${_followUpAt!.month}/${_followUpAt!.year} ${TimeOfDay.fromDateTime(_followUpAt!).format(context)}')),
        if (_followUpAt != null) Align(alignment: AlignmentDirectional.centerStart, child: TextButton(onPressed: () => setState(() => _followUpAt = null), child: const Text('إزالة موعد المتابعة'))),
        const SizedBox(height: 24),
        FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ النشاط')),
      ]))),
    ));
  }
}
