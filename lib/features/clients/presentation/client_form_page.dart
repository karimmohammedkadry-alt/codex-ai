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
  late ClientStatus _status = widget.client?.status ?? ClientStatus.newLead;
  bool _saving = false;
  @override
  void dispose() { _name.dispose(); _company.dispose(); _phone.dispose(); _email.dispose(); _notes.dispose(); super.dispose(); }
  String? _required(String? value) => value == null || value.trim().isEmpty
      ? (Localizations.localeOf(context).languageCode == 'ar' ? 'الحقل مطلوب' : 'This field is required')
      : null;
  Future<void> _save() async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final old = widget.client;
    final client = Client(id: old?.id ?? generateUuidV4(), name: _name.text.trim(), company: _company.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), status: _status, notes: _notes.text.trim(), assignedToUserId: old?.assignedToUserId, createdByUserId: old?.createdByUserId, source: old?.source);
    try {
      await ref.read(clientsActionsProvider).save(client);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isArabic ? 'تعذر حفظ العميل: $e' : 'Could not save client: $e')));
    } finally { if (mounted) setState(() => _saving = false); }
  }
  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Directionality(textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr, child: Scaffold(
    appBar: AppBar(title: Text(widget.client == null ? (isArabic ? 'إضافة عميل' : 'Add client') : (isArabic ? 'تعديل العميل' : 'Edit client'))),
    body: Form(key: _formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
      TextFormField(controller: _name, validator: _required, decoration: InputDecoration(labelText: isArabic ? 'اسم العميل *' : 'Client name *')),
      const SizedBox(height: 12), TextFormField(controller: _company, decoration: InputDecoration(labelText: isArabic ? 'الشركة' : 'Company')),
      const SizedBox(height: 12), TextFormField(controller: _phone, validator: _required, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: isArabic ? 'رقم الهاتف *' : 'Phone number *')),
      const SizedBox(height: 12), TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: isArabic ? 'البريد الإلكتروني' : 'Email')),
      const SizedBox(height: 12), DropdownButtonFormField<ClientStatus>(value: _status, decoration: InputDecoration(labelText: isArabic ? 'حالة العميل' : 'Client status'), items: ClientStatus.values.map((s) => DropdownMenuItem(value: s, child: Text(switch(s) { ClientStatus.newLead => isArabic ? 'جديد' : 'New', ClientStatus.contacted => isArabic ? 'تم التواصل' : 'Contacted', ClientStatus.interested => isArabic ? 'مهتم' : 'Interested', ClientStatus.notInterested => isArabic ? 'غير مهتم' : 'Not interested', ClientStatus.qualified => isArabic ? 'مؤهل' : 'Qualified', ClientStatus.converted => isArabic ? 'تم التحويل' : 'Converted', ClientStatus.inactive => isArabic ? 'غير نشط' : 'Inactive' }))).toList(), onChanged: (v) { if (v != null) setState(() => _status = v); }),
      const SizedBox(height: 12), TextFormField(controller: _notes, maxLines: 4, decoration: InputDecoration(labelText: isArabic ? 'ملاحظات' : 'Notes')),
      const SizedBox(height: 24), FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? (isArabic ? 'جارٍ الحفظ...' : 'Saving...') : (isArabic ? 'حفظ العميل' : 'Save client'))),
    ])),
  ));
  }
}
