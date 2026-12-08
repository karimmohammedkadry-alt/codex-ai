import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';
import '../domain/client.dart';
import 'clients_providers.dart';

class ClientFormPage extends ConsumerStatefulWidget {
  const ClientFormPage({super.key, this.client, this.isEditRoute = false});
  final Client? client;
  final bool isEditRoute;
  @override
  ConsumerState<ClientFormPage> createState() => _ClientFormPageState();
}

class _ClientFormPageState extends ConsumerState<ClientFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.client?.name ?? '');
  late final _company = TextEditingController(text: widget.client?.company ?? '');
  late final _phone = TextEditingController(text: widget.client?.phone ?? '');
  late final _email = TextEditingController(text: widget.client?.email ?? '');
  late final _source = TextEditingController(text: widget.client?.source ?? '');
  late final _notes = TextEditingController(text: widget.client?.notes ?? '');
  late ClientStatus _status = widget.client?.status ?? ClientStatus.newLead;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose(); _company.dispose(); _phone.dispose();
    _email.dispose(); _source.dispose(); _notes.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'الحقل مطلوب' : null;

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
        ? null : 'اكتب بريدًا إلكترونيًا صحيحًا';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final old = widget.client;
    final client = Client(
      id: old?.id ?? generateUuidV4(),
      name: _name.text.trim(), company: _company.text.trim(),
      phone: _phone.text.trim(), email: _email.text.trim(),
      source: _source.text.trim(), status: _status, notes: _notes.text.trim(),
      assignedToUserId: old?.assignedToUserId,
      createdByUserId: old?.createdByUserId,
    );
    try {
      await ref.read(clientsActionsProvider).save(client);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر حفظ العميل: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _statusLabel(ClientStatus status) => switch (status) {
    ClientStatus.newLead => 'جديد',
    ClientStatus.contacted => 'تم التواصل',
    ClientStatus.interested => 'مهتم',
    ClientStatus.notInterested => 'غير مهتم',
    ClientStatus.qualified => 'مؤهل',
    ClientStatus.converted => 'تم التحويل',
    ClientStatus.inactive => 'غير نشط',
  };

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final userId = ref.watch(sessionUserProvider).valueOrNull?.id;
    final canEdit = widget.client != null &&
        (policy?.allows(CodexPermission.manageClients) == true ||
         (policy?.allows(CodexPermission.updateAssignedClients) == true &&
          widget.client!.assignedToUserId == userId && userId != null));
    final canCreate = !widget.isEditRoute && widget.client == null &&
        policy?.allows(CodexPermission.manageClients) == true;
    if (!canEdit && !canCreate) {
      return const Scaffold(
        body: Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('ليس لديك صلاحية لتنفيذ هذا الإجراء.'),
        )),
      );
    }
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: Text(widget.client == null ? 'إضافة عميل' : 'تعديل العميل')),
        body: ResponsiveContent(maxWidth: 760, child: Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(controller: _name, validator: _required,
              decoration: const InputDecoration(labelText: 'اسم العميل *')),
            const SizedBox(height: 12),
            TextFormField(controller: _company,
              decoration: const InputDecoration(labelText: 'الشركة')),
            const SizedBox(height: 12),
            TextFormField(controller: _phone, validator: _required,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'رقم الهاتف *')),
            const SizedBox(height: 12),
            TextFormField(controller: _email, keyboardType: TextInputType.emailAddress,
              validator: _validateEmail,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
            const SizedBox(height: 12),
            TextFormField(controller: _source,
              decoration: const InputDecoration(labelText: 'مصدر العميل (إعلان، ترشيح، سوشيال ميديا...)')),
            const SizedBox(height: 12),
            DropdownButtonFormField<ClientStatus>(
              value: _status,
              decoration: const InputDecoration(labelText: 'حالة العميل'),
              items: ClientStatus.values.map((status) => DropdownMenuItem(
                value: status, child: Text(_statusLabel(status)))).toList(),
              onChanged: (value) { if (value != null) setState(() => _status = value); },
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _notes, maxLines: 4,
              decoration: const InputDecoration(labelText: 'ملاحظات')),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ العميل')),
          ]),
        )),
      ),
    );
  }
}
