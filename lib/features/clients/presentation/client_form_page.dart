import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/utils/uuid.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../../../core/widgets/codex_page_header.dart';
import '../domain/client.dart';
import 'clients_providers.dart';

class ClientEditLoader extends ConsumerWidget {
  const ClientEditLoader({required this.clientId, super.key});
  final String clientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clients = ref.watch(clientsProvider);
    return clients.when(
      loading: () => const Scaffold(body: CodexLoadingSkeleton()),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('تعديل العميل')),
        body: Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('تعذر تحميل بيانات العميل: $error', textAlign: TextAlign.center),
        )),
      ),
      data: (items) {
        final matches = items.where((item) => item.id == clientId);
        if (matches.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: const Text('تعديل العميل')),
            body: const Center(child: Text('العميل غير موجود أو لا تملك صلاحية الوصول إليه.')),
          );
        }
        return ClientFormPage(client: matches.first);
      },
    );
  }
}

class ClientFormPage extends ConsumerStatefulWidget {
  const ClientFormPage({super.key, this.client});
  final Client? client;
  @override
  ConsumerState<ClientFormPage> createState() => _ClientFormPageState();
}
class _ClientFormPageState extends ConsumerState<ClientFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.client?.name ?? '');
  late final _company = TextEditingController(text: widget.client?.company ?? '');
  late final _phone = TextEditingController(text: widget.client?.phone ?? '');
  late final _email = TextEditingController(text: widget.client?.email ?? '');
  late final _address = TextEditingController(text: widget.client?.address ?? '');
  late final _notes = TextEditingController(text: widget.client?.notes ?? '');
  late ClientStatus _status = widget.client?.status ?? ClientStatus.newLead;
  bool _saving = false;
  DateTime? _nextFollowUpAt;
  @override
  void dispose() { _name.dispose(); _company.dispose(); _phone.dispose(); _email.dispose(); _address.dispose(); _notes.dispose(); super.dispose(); }
  @override
  void initState() {
    super.initState();
    _nextFollowUpAt = DateTime.tryParse(widget.client?.nextFollowUpAt ?? '')?.toLocal();
  }
  String? _required(String? value) => value == null || value.trim().isEmpty ? 'الحقل مطلوب' : null;
  String? _phoneValidator(String? value) {
    if (widget.client?.source == 'CODEX Sales Contact Pack' && (value == null || value.trim().isEmpty)) return null;
    return _required(value);
  }
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final old = widget.client;
    final client = Client(id: old?.id ?? generateUuidV4(), name: _name.text.trim(), company: _company.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), address: _address.text.trim(), status: _status, notes: _notes.text.trim(), assignedToUserId: old?.assignedToUserId, createdByUserId: old?.createdByUserId, source: old?.source, customFields: old?.customFields ?? const {}, lastContactedAt: old?.lastContactedAt, nextFollowUpAt: _nextFollowUpAt?.toUtc().toIso8601String(), importBatchId: old?.importBatchId, createdAt: old?.createdAt, updatedAt: old?.updatedAt, isArchived: old?.isArchived ?? false);
    try {
      await ref.read(clientsActionsProvider).save(client);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ العميل: $e')));
    } finally { if (mounted) setState(() => _saving = false); }
  }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(
    appBar: AppBar(title: Text(widget.client == null ? 'إضافة عميل' : 'تعديل العميل')),
    body: Form(key: _formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
      CodexPageHeader(
        icon: widget.client == null ? Icons.person_add_alt_1_outlined : Icons.manage_accounts_outlined,
        title: widget.client == null ? 'إضافة عميل' : 'تعديل بيانات العميل',
        subtitle: 'أدخل بيانات العميل الأساسية ووسائل التواصل.',
      ),
      const SizedBox(height: 16),
      TextFormField(controller: _name, validator: _required, decoration: const InputDecoration(labelText: 'اسم العميل *')),
      const SizedBox(height: 12), TextFormField(controller: _company, decoration: const InputDecoration(labelText: 'الشركة')),
      const SizedBox(height: 12), TextFormField(controller: _phone, validator: _phoneValidator, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: widget.client?.source == 'CODEX Sales Contact Pack' ? 'رقم الهاتف (يمكن استكماله لاحقًا)' : 'رقم الهاتف *', helperText: widget.client?.source == 'CODEX Sales Contact Pack' ? 'استكمل الرقم عند التحقق منه من مصدر موثوق' : 'رقم الهاتف إلزامي')),
      const SizedBox(height: 12), TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني (اختياري)')),
      const SizedBox(height: 12), TextFormField(controller: _address, maxLines: 2, decoration: const InputDecoration(labelText: 'العنوان (اختياري)')),
      const SizedBox(height: 12), DropdownButtonFormField<ClientStatus>(value: _status, decoration: const InputDecoration(labelText: 'حالة العميل'), items: ClientStatus.values.map((s) => DropdownMenuItem(value: s, child: Text(switch(s) { ClientStatus.newLead => 'جديد', ClientStatus.contacted => 'تم التواصل', ClientStatus.interested => 'مهتم', ClientStatus.notInterested => 'غير مهتم', ClientStatus.qualified => 'مؤهل', ClientStatus.converted => 'تم التحويل', ClientStatus.inactive => 'غير نشط' }))).toList(), onChanged: (v) { if (v != null) setState(() => _status = v); }),
      const SizedBox(height: 12), TextFormField(controller: _notes, maxLines: 4, decoration: const InputDecoration(labelText: 'ملاحظات')),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.event_available_outlined),
          title: const Text('موعد المتابعة القادم'),
          subtitle: Text(_nextFollowUpAt == null
              ? 'لم يتم تحديد موعد'
              : '${_nextFollowUpAt!.day.toString().padLeft(2, '0')}/${_nextFollowUpAt!.month.toString().padLeft(2, '0')}/${_nextFollowUpAt!.year}'),
          trailing: Wrap(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'تحديد الموعد',
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _nextFollowUpAt ?? DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => _nextFollowUpAt = picked);
              },
              icon: const Icon(Icons.calendar_month_outlined),
            ),
            if (_nextFollowUpAt != null)
              IconButton(
                tooltip: 'مسح الموعد',
                onPressed: () => setState(() => _nextFollowUpAt = null),
                icon: const Icon(Icons.close),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 24), FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ العميل')),
    ])),
  ));
}
