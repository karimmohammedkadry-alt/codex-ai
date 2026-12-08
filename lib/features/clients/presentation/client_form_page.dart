import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/utils/uuid.dart';
import '../domain/client.dart';
import 'clients_providers.dart';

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
  late final _notes = TextEditingController(text: widget.client?.notes ?? '');
  late final _source = TextEditingController(text: widget.client?.source ?? '');
  late ClientStatus _status = widget.client?.status ?? ClientStatus.newLead;
  bool _saving = false;
  @override
  void dispose() { _name.dispose(); _company.dispose(); _phone.dispose(); _email.dispose(); _notes.dispose(); _source.dispose(); super.dispose(); }
  String? _required(String? value) => value == null || value.trim().isEmpty ? 'الحقل مطلوب' : null;
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final old = widget.client;
    final client = Client(id: old?.id ?? generateUuidV4(), name: _name.text.trim(), company: _company.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), status: _status, notes: _notes.text.trim(), source: _source.text.trim(), assignedToUserId: old?.assignedToUserId, createdByUserId: old?.createdByUserId);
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
      TextFormField(controller: _name, validator: _required, decoration: const InputDecoration(labelText: 'اسم العميل *')),
      const SizedBox(height: 12), TextFormField(controller: _company, decoration: const InputDecoration(labelText: 'الشركة')),
      const SizedBox(height: 12), TextFormField(controller: _phone, validator: _required, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف *')),
      const SizedBox(height: 12), TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني'), validator: (v) { final value = v?.trim() ?? ''; return value.isNotEmpty && !RegExp(r'^[^@\\s]+@[^@\\s]+\\.[^@\\s]+
      const SizedBox(height: 12), DropdownButtonFormField<ClientStatus>(value: _status, decoration: const InputDecoration(labelText: 'حالة العميل'), items: ClientStatus.values.map((s) => DropdownMenuItem(value: s, child: Text(switch(s) { ClientStatus.newLead => 'جديد', ClientStatus.contacted => 'تم التواصل', ClientStatus.interested => 'مهتم', ClientStatus.notInterested => 'غير مهتم', ClientStatus.qualified => 'مؤهل', ClientStatus.converted => 'تم التحويل', ClientStatus.inactive => 'غير نشط' }))).toList(), onChanged: (v) { if (v != null) setState(() => _status = v); }),
      const SizedBox(height: 12), TextFormField(controller: _notes, maxLines: 4, decoration: const InputDecoration(labelText: 'ملاحظات')),
      const SizedBox(height: 24), FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ العميل')),
    ])),
  ));
}
).hasMatch(value) ? 'اكتب بريدًا إلكترونيًا صحيحًا' : null; }),
      const SizedBox(height: 12), TextFormField(controller: _source, decoration: const InputDecoration(labelText: 'مصدر العميل (إعلان، ترشيح، سوشيال ميديا...)')),
      const SizedBox(height: 12), DropdownButtonFormField<ClientStatus>(value: _status, decoration: const InputDecoration(labelText: 'حالة العميل'), items: ClientStatus.values.map((s) => DropdownMenuItem(value: s, child: Text(switch(s) { ClientStatus.newLead => 'جديد', ClientStatus.contacted => 'تم التواصل', ClientStatus.interested => 'مهتم', ClientStatus.notInterested => 'غير مهتم', ClientStatus.qualified => 'مؤهل', ClientStatus.converted => 'تم التحويل', ClientStatus.inactive => 'غير نشط' }))).toList(), onChanged: (v) { if (v != null) setState(() => _status = v); }),
      const SizedBox(height: 12), TextFormField(controller: _notes, maxLines: 4, decoration: const InputDecoration(labelText: 'ملاحظات')),
      const SizedBox(height: 24), FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ العميل')),
    ])),
  ));
}
