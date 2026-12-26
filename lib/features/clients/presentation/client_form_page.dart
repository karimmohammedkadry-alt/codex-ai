import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/utils/uuid.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import '../domain/client.dart';
import 'clients_providers.dart';


class _ClientFormHero extends StatelessWidget {
  const _ClientFormHero({required this.isEditing, this.clientName});

  final bool isEditing;
  final String? clientName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF2563EB), Color(0xFF1E3A8A), Color(0xFF080A0F)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.14),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Icon(
              isEditing ? Icons.manage_accounts_rounded : Icons.person_add_alt_1_rounded,
              color: Colors.white,
              size: 25,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CODEX CLIENT MANAGEMENT',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.74),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  codexText(context, isEditing ? 'تحديث ملف العميل' : 'إنشاء ملف عميل جديد'),
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  codexText(context, isEditing ? (clientName ?? 'مراجعة بيانات العميل') : 'أضف بيانات دقيقة لتسهيل إدارة العلاقة التجارية.'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 12, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ClientEditLoader extends ConsumerWidget {
  const ClientEditLoader({required this.clientId, super.key});
  final String clientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clients = ref.watch(clientsProvider);
    return clients.when(
      loading: () => const Scaffold(body: CodexLoadingSkeleton()),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: Text(codexText(context, 'تعديل العميل'))),
        body: Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(codexText(context, 'تعذر تحميل بيانات العميل. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => ref.invalidate(clientsProvider),
              icon: const Icon(Icons.refresh),
              label: Text(codexText(context, 'إعادة المحاولة')),
            ),
          ]),
        )),
      ),
      data: (items) {
        final matches = items.where((item) => item.id == clientId);
        if (matches.isEmpty) {
          return Scaffold(
            appBar: AppBar(title: Text(codexText(context, 'تعديل العميل'))),
            body: Center(child: Text(codexText(context, 'العميل غير موجود أو لا تملك صلاحية الوصول إليه.'))),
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
    if (widget.client?.source == 'CODEX Sales Contact Pack' &&
        (value == null || value.trim().isEmpty)) return null;
    final requiredError = _required(value);
    if (requiredError != null) return codexText(context, requiredError);
    final digits = value!.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8 || digits.length > 15) {
      return codexText(context, 'أدخل رقم هاتف صحيحًا من 8 إلى 15 رقمًا.');
    }
    return null;
  }
  String? _emailValidator(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return null;
    final valid = RegExp(r'^[^@\\s]+@[^@\\s]+\\.[^@\\s]+
    setState(() => _saving = true);
    final old = widget.client;
    final client = Client(id: old?.id ?? generateUuidV4(), name: _name.text.trim(), company: _company.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), address: _address.text.trim(), status: _status, notes: _notes.text.trim(), assignedToUserId: old?.assignedToUserId, createdByUserId: old?.createdByUserId, source: old?.source, customFields: old?.customFields ?? const {}, lastContactedAt: old?.lastContactedAt, nextFollowUpAt: _nextFollowUpAt?.toUtc().toIso8601String(), importBatchId: old?.importBatchId, createdAt: old?.createdAt, updatedAt: old?.updatedAt, isArchived: old?.isArchived ?? false);
    try {
      await ref.read(clientsActionsProvider).save(client);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر حفظ بيانات العميل. حاول مرة أخرى، وإذا استمرت المشكلة تواصل مع مسؤول النظام.'))));
    } finally { if (mounted) setState(() => _saving = false); }
  }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(
    appBar: AppBar(title: Text(codexText(context, widget.client == null ? 'إضافة عميل' : 'تعديل العميل'))),
    body: Form(key: _formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
      _ClientFormHero(isEditing: widget.client != null, clientName: widget.client?.name),
      const SizedBox(height: 16),
      TextFormField(controller: _name, validator: (value) => _required(value) == null ? null : codexText(context, 'الحقل مطلوب'), decoration: InputDecoration(labelText: codexText(context, 'اسم العميل *'))),
      const SizedBox(height: 12), TextFormField(controller: _company, decoration: InputDecoration(labelText: codexText(context, 'الشركة'))),
      const SizedBox(height: 12), TextFormField(controller: _phone, validator: _phoneValidator, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: codexText(context, widget.client?.source == 'CODEX Sales Contact Pack' ? 'رقم الهاتف (يمكن استكماله لاحقًا)' : 'رقم الهاتف *'), helperText: codexText(context, widget.client?.source == 'CODEX Sales Contact Pack' ? 'استكمل الرقم عند التحقق منه من مصدر موثوق' : 'رقم الهاتف إلزامي'))),
      const SizedBox(height: 12), TextFormField(controller: _email, validator: _emailValidator, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: codexText(context, 'البريد الإلكتروني (اختياري)'))),
      const SizedBox(height: 12), TextFormField(controller: _address, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'العنوان (اختياري)'))),
      const SizedBox(height: 12), DropdownButtonFormField<ClientStatus>(value: _status, decoration: InputDecoration(labelText: codexText(context, 'حالة العميل')), items: ClientStatus.values.map((s) => DropdownMenuItem(value: s, child: Text(codexText(context, switch(s) { ClientStatus.newLead => 'جديد', ClientStatus.contacted => 'تم التواصل', ClientStatus.interested => 'مهتم', ClientStatus.notInterested => 'غير مهتم', ClientStatus.qualified => 'مؤهل', ClientStatus.converted => 'تم التحويل', ClientStatus.inactive => 'غير نشط' })))).toList(), onChanged: (v) { if (v != null) setState(() => _status = v); }),
      const SizedBox(height: 12), TextFormField(controller: _notes, maxLines: 4, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات'))),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.event_available_outlined),
          title: Text(codexText(context, 'موعد المتابعة القادم')),
          subtitle: Text(_nextFollowUpAt == null
              ? codexText(context, 'لم يتم تحديد موعد')
              : '${_nextFollowUpAt!.day.toString().padLeft(2, '0')}/${_nextFollowUpAt!.month.toString().padLeft(2, '0')}/${_nextFollowUpAt!.year}'),
          trailing: Wrap(children: [
            IconButton(
              tooltip: codexText(context, 'تحديد الموعد'),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _nextFollowUpAt ?? DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => _nextFollowUpAt = picked);
              },
              icon: const Icon(Icons.calendar_month_outlined),
            ),
            if (_nextFollowUpAt != null)
              IconButton(
                tooltip: codexText(context, 'مسح الموعد'),
                onPressed: () => setState(() => _nextFollowUpAt = null),
                icon: const Icon(Icons.close),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 24), FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(codexText(context, _saving ? 'جارٍ الحفظ...' : 'حفظ العميل'))),
    ])),
  ));
}
).hasMatch(email);
    return valid ? null : codexText(context, 'أدخل بريدًا إلكترونيًا صحيحًا.');
  }
  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final old = widget.client;
    final client = Client(id: old?.id ?? generateUuidV4(), name: _name.text.trim(), company: _company.text.trim(), phone: _phone.text.trim(), email: _email.text.trim(), address: _address.text.trim(), status: _status, notes: _notes.text.trim(), assignedToUserId: old?.assignedToUserId, createdByUserId: old?.createdByUserId, source: old?.source, customFields: old?.customFields ?? const {}, lastContactedAt: old?.lastContactedAt, nextFollowUpAt: _nextFollowUpAt?.toUtc().toIso8601String(), importBatchId: old?.importBatchId, createdAt: old?.createdAt, updatedAt: old?.updatedAt, isArchived: old?.isArchived ?? false);
    try {
      await ref.read(clientsActionsProvider).save(client);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر حفظ بيانات العميل. حاول مرة أخرى، وإذا استمرت المشكلة تواصل مع مسؤول النظام.'))));
    } finally { if (mounted) setState(() => _saving = false); }
  }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: Scaffold(
    appBar: AppBar(title: Text(codexText(context, widget.client == null ? 'إضافة عميل' : 'تعديل العميل'))),
    body: Form(key: _formKey, child: ListView(padding: const EdgeInsets.all(16), children: [
      _ClientFormHero(isEditing: widget.client != null, clientName: widget.client?.name),
      const SizedBox(height: 16),
      TextFormField(controller: _name, validator: (value) => _required(value) == null ? null : codexText(context, 'الحقل مطلوب'), decoration: InputDecoration(labelText: codexText(context, 'اسم العميل *'))),
      const SizedBox(height: 12), TextFormField(controller: _company, decoration: InputDecoration(labelText: codexText(context, 'الشركة'))),
      const SizedBox(height: 12), TextFormField(controller: _phone, validator: _phoneValidator, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: codexText(context, widget.client?.source == 'CODEX Sales Contact Pack' ? 'رقم الهاتف (يمكن استكماله لاحقًا)' : 'رقم الهاتف *'), helperText: codexText(context, widget.client?.source == 'CODEX Sales Contact Pack' ? 'استكمل الرقم عند التحقق منه من مصدر موثوق' : 'رقم الهاتف إلزامي'))),
      const SizedBox(height: 12), TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: codexText(context, 'البريد الإلكتروني (اختياري)'))),
      const SizedBox(height: 12), TextFormField(controller: _address, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'العنوان (اختياري)'))),
      const SizedBox(height: 12), DropdownButtonFormField<ClientStatus>(value: _status, decoration: InputDecoration(labelText: codexText(context, 'حالة العميل')), items: ClientStatus.values.map((s) => DropdownMenuItem(value: s, child: Text(codexText(context, switch(s) { ClientStatus.newLead => 'جديد', ClientStatus.contacted => 'تم التواصل', ClientStatus.interested => 'مهتم', ClientStatus.notInterested => 'غير مهتم', ClientStatus.qualified => 'مؤهل', ClientStatus.converted => 'تم التحويل', ClientStatus.inactive => 'غير نشط' })))).toList(), onChanged: (v) { if (v != null) setState(() => _status = v); }),
      const SizedBox(height: 12), TextFormField(controller: _notes, maxLines: 4, decoration: InputDecoration(labelText: codexText(context, 'ملاحظات'))),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.event_available_outlined),
          title: Text(codexText(context, 'موعد المتابعة القادم')),
          subtitle: Text(_nextFollowUpAt == null
              ? codexText(context, 'لم يتم تحديد موعد')
              : '${_nextFollowUpAt!.day.toString().padLeft(2, '0')}/${_nextFollowUpAt!.month.toString().padLeft(2, '0')}/${_nextFollowUpAt!.year}'),
          trailing: Wrap(children: [
            IconButton(
              tooltip: codexText(context, 'تحديد الموعد'),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _nextFollowUpAt ?? DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => _nextFollowUpAt = picked);
              },
              icon: const Icon(Icons.calendar_month_outlined),
            ),
            if (_nextFollowUpAt != null)
              IconButton(
                tooltip: codexText(context, 'مسح الموعد'),
                onPressed: () => setState(() => _nextFollowUpAt = null),
                icon: const Icon(Icons.close),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 24), FilledButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(codexText(context, _saving ? 'جارٍ الحفظ...' : 'حفظ العميل'))),
    ])),
  ));
}
