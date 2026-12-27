import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'clients_providers.dart';
import '../../../core/localization/codex_localization.dart';
import '../domain/client.dart';

final clientActivitiesProvider = FutureProvider.family<List<Map<String, dynamic>>, String>((ref, clientId) async {
  final db = ref.watch(supabaseClientProvider);
  if (db == null) throw StateError('تعذر الاتصال بالخدمة.');
  final policy = ref.watch(accessPolicyProvider).valueOrNull;
  if (policy == null) throw StateError('تعذر التحقق من صلاحيات سجل العميل.');

  final timeline = <Map<String, dynamic>>[];
  final loaders = <Future<void> Function()>[];

  if (policy.allows(CodexPermission.viewCrm)) {
    loaders.add(() async {
      try {
        const pageSize = 200;
        final rows = <Map<String, dynamic>>[];
        var offset = 0;
        while (true) {
          final page = await db.from('client_activities')
              .select('id,activity_type,title,description,outcome,occurred_at,follow_up_status,follow_up_at')
              .eq('client_id', clientId)
              .order('occurred_at', ascending: false)
              .order('id', ascending: false)
              .range(offset, offset + pageSize - 1);
          rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
          if (page.length < pageSize) break;
          offset += page.length;
        }
        for (final row in rows) {
          timeline.add({...row, 'origin': 'crm'});
        }
      } catch (_) {
        // CRM history is supplementary; keep other permitted client history visible.
      }
    });
  }

  if (policy.allows(CodexPermission.viewSales)) {
    loaders.add(() async {
      try {
        const pageSize = 200;
        final rows = <Map<String, dynamic>>[];
        var offset = 0;
        while (true) {
          final page = await db.from('sales_activities')
              .select('id,opportunity_id,activity_type,title,description,outcome,occurred_at,follow_up_at,follow_up_status')
              .eq('client_id', clientId)
              .order('occurred_at', ascending: false)
              .order('id', ascending: false)
              .range(offset, offset + pageSize - 1);
          rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
          if (page.length < pageSize) break;
          offset += page.length;
        }
        for (final row in rows) {
          timeline.add({...row, 'origin': 'sales'});
        }
      } catch (_) {
        // Sales activities are optional and must not hide other timeline entries.
      }
    });

    loaders.add(() async {
      try {
        const pageSize = 200;
        final rows = <Map<String, dynamic>>[];
        var offset = 0;
        while (true) {
          final page = await db.from('sales_opportunities')
              .select('id,title,stage,amount,currency,expected_close_date,updated_at')
              .eq('client_id', clientId)
              .order('updated_at', ascending: false)
              .order('id', ascending: false)
              .range(offset, offset + pageSize - 1);
          rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
          if (page.length < pageSize) break;
          offset += page.length;
        }
        for (final row in rows) {
          timeline.add({
            'id': 'opportunity-${row['id']}',
            'origin': 'opportunity',
            'activity_type': 'opportunity',
            'title': 'فرصة بيع: ${row['title']}',
            'description': 'المرحلة: ${row['stage']} • القيمة: ${row['amount']} ${row['currency']}',
            'outcome': row['expected_close_date'] == null
                ? null
                : 'الإغلاق المتوقع: ${row['expected_close_date']}',
            'occurred_at': row['updated_at'],
          });
        }
      } catch (_) {
        // Opportunities are optional enrichment for the client timeline.
      }
    });
  }

  if (policy.allows(CodexPermission.viewTasks) ||
      policy.allows(CodexPermission.manageTasks)) {
    loaders.add(() async {
      try {
        const pageSize = 200;
        final rows = <Map<String, dynamic>>[];
        var offset = 0;
        while (true) {
          final page = await db.from('tasks')
              .select('id,title,description,status,priority,due_at,created_at')
              .eq('client_id', clientId)
              .order('created_at', ascending: false)
              .order('id', ascending: false)
              .range(offset, offset + pageSize - 1);
          rows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
          if (page.length < pageSize) break;
          offset += page.length;
        }
        for (final row in rows) {
          timeline.add({
            'id': 'task-${row['id']}',
            'origin': 'task',
            'activity_type': 'task',
            'title': 'مهمة: ${row['title']}',
            'description': row['description'],
            'outcome': 'الحالة: ${row['status']} • الأولوية: ${row['priority']}',
            'occurred_at': row['created_at'],
            'follow_up_at': row['due_at'],
          });
        }
      } catch (_) {
        // Task history is optional and must not block CRM or sales history.
      }
    });
  }

  await Future.wait(loaders.map((load) => load()));
  // Parse each timestamp once instead of reparsing both sides of every
  // comparison during an O(n log n) sort. Keep insertion order for ties.
  final datedTimeline = <({Map<String, dynamic> activity, DateTime occurredAt, int order})>[];
  for (var index = 0; index < timeline.length; index++) {
    final activity = timeline[index];
    final occurredAt = DateTime.tryParse(
          activity['occurred_at']?.toString() ?? '',
        ) ??
        DateTime(1970);
    datedTimeline.add((
      activity: activity,
      occurredAt: occurredAt,
      order: index,
    ));
  }
  datedTimeline.sort((a, b) {
    final byDate = b.occurredAt.compareTo(a.occurredAt);
    return byDate != 0 ? byDate : a.order.compareTo(b.order);
  });
  return datedTimeline.map((entry) => entry.activity).toList(growable: false);
});


class ClientDetailsPage extends ConsumerWidget {
  const ClientDetailsPage({super.key, required this.clientId});
  final String clientId;

  Future<void> _verifyLeadPhone(BuildContext context, WidgetRef ref, Client client) async {
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    try {
      final updated = await db.from('clients').update({
        'custom_fields': {
          ...client.customFields,
          'phone_status': 'تم التحقق يدويًا',
          'phone_verified_at': DateTime.now().toUtc().toIso8601String(),
          'phone_verified_by_uid': uid,
        },
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', client.id).select('id').maybeSingle();
      if (updated == null) {
        throw StateError(codexText(context, 'لم يتم تسجيل التحقق؛ ربما لم يعد العميل متاحًا أو لا تملك الصلاحية.'));
      }
      ref.invalidate(clientsProvider);
      ref.invalidate(clientByIdProvider(client.id));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تم تسجيل التحقق اليدوي من رقم الهاتف.'))),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر تسجيل التحقق. تحقق من صلاحية تحديث العميل وحاول مرة أخرى.'))),
        );
      }
    }
  }

  Future<void> _openClientEmail(BuildContext context, Client client) async {
    final email = client.email.trim();
    final at = email.indexOf('@');
    final validEmail = at > 0 &&
        email.lastIndexOf('.') > at + 1 &&
        !email.contains(' ');
    if (!validEmail) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'البريد الإلكتروني غير صالح. راجع بيانات العميل أولًا.'))),
      );
      return;
    }
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {'subject': codexText(context, 'متابعة من CODEX')},
    );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق البريد الإلكتروني.'))),
      );
    }
  }

    final phoneStatus = client.customFields['phone_status']?.toString() ?? '';
    if (client.source == 'CODEX Sales Contact Pack' && phoneStatus != 'تم التحقق يدويًا') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'رقم الهاتف منقول من دليل ولم يتم التحقق منه بعد. تحقّق منه يدويًا أولًا.'))),
      );
      return;
    }
    final rawPhone = client.phone.toString().replaceAll(RegExp(r'[^0-9+]'), '');
    var phone = rawPhone.replaceAll('+', '');
    if (phone.startsWith('00')) phone = phone.substring(2);
    if (phone.startsWith('0')) phone = '20${phone.substring(1)}';
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'رقم العميل غير صالح لفتح واتساب.'))));
      return;
    }
    var message = codexText(context, 'أهلاً ${client.name}، معك فريق CODEX. يسعدنا نتابع مع حضرتك بخصوص خدماتنا البرمجية.');
    final supabase = ref.read(supabaseClientProvider);
    if (supabase != null) {
      try {
        final rows = await supabase.from('whatsapp_templates').select('id,name,body').eq('is_active', true).order('name');
        if (rows.isNotEmpty && context.mounted) {
          final selected = await showModalBottomSheet<Map<String,dynamic>>(
            context: context,
            showDragHandle: true,
            builder: (sheetContext) => SafeArea(child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                Text(codexText(context, 'اختيار قالب الرسالة'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                const SizedBox(height: 10),
                ...rows.map((row) {
                  final item = Map<String,dynamic>.from(row);
                  return ListTile(
                    leading: const Icon(Icons.message_outlined),
                    title: Text(item['name'] as String),
                    subtitle: Text(item['body'] as String, maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(sheetContext, item),
                  );
                }),
                ListTile(
                  leading: const Icon(Icons.edit_note),
                  title: Text(codexText(context, 'رسالة ترحيب افتراضية')),
                  onTap: () => Navigator.pop(sheetContext, {'body': message}),
                ),
              ],
            )),
          );
          if (selected == null) return;
          message = (selected['body'] as String? ?? message)
              .replaceAll('{{client_name}}', client.name)
              .replaceAll('{{company}}', client.company)
              .replaceAll('{{phone}}', client.phone);
        }
      } catch (_) {
        // WhatsApp remains available with a safe default message if templates cannot load.
      }
    }
    final uri = Uri.https('wa.me', '/$phone', {'text': message});
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح واتساب على هذا الجهاز.'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clientAsync = ref.watch(clientByIdProvider(clientId));
    final policy = ref.watch(accessPolicyProvider);
    final activities = ref.watch(clientActivitiesProvider(clientId));
    final assignmentHistory = ref.watch(clientAssignmentHistoryProvider(clientId));
    final assigneeNames = ref.watch(clientAssigneeNamesProvider(clientId)).valueOrNull ?? const <String, String>{};
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: Text(codexText(context, 'تفاصيل العميل')), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())), body: clientAsync.when(
      loading: () => const CodexLoadingSkeleton(),
      error: (error, _) => Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(codexText(context, 'تعذر تحميل بيانات العميل. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => ref.invalidate(clientByIdProvider(clientId)),
            icon: const Icon(Icons.refresh),
            label: Text(codexText(context, 'إعادة المحاولة')),
          ),
        ]),
      )),
      data: (client) {
        if (client == null) return Center(child: Text(codexText(context, 'العميل غير موجود')));
        final phoneCanBeVerified = client.hasUsablePhone;
        final importedLead = client.isImportedLead;
        final phoneVerified = client.isPhoneManuallyVerified;
        final canUseWhatsApp = client.canUseWhatsApp;
        return ListView(padding: const EdgeInsets.all(16), children: [
          _ClientDetailsHero(name: client.name, company: client.company, status: client.statusLabel),
          if (client.isArchived)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Chip(
                avatar: const Icon(Icons.archive_outlined, size: 18),
                label: Text(codexText(context, 'عميل مؤرشف')),
              ),
            ),
          const SizedBox(height: 12),
          _DetailTile(icon: Icons.phone_outlined, label: codexText(context, 'رقم الهاتف'), value: client.phone),
          _DetailTile(
            icon: Icons.assignment_ind_outlined,
            label: codexText(context, 'الموظف المسؤول'),
            value: client.assignedToUserId == null
                ? codexText(context, 'غير مسند')
                : client.assignedToUserId == currentUid
                    ? codexText(context, 'أنت')
                    : assigneeNames[client.assignedToUserId] ?? codexText(context, 'موظف آخر'),
          ),
          const SizedBox(height: 8),
          Text(
            codexText(context, 'سجل إسناد العميل'),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            codexText(context, 'يظهر السجل المتاح لحسابك حسب صلاحيات الوصول.'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          assignmentHistory.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(children: [
              Expanded(child: Text(codexText(context, 'تعذر تحميل سجل الإسناد.'))),
              IconButton(
                tooltip: codexText(context, 'إعادة المحاولة'),
                onPressed: () => ref.invalidate(clientAssignmentHistoryProvider(clientId)),
                icon: const Icon(Icons.refresh),
              ),
            ]),
            data: (history) => history.isEmpty
                ? Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(codexText(context, 'لا يوجد سجل إسناد محفوظ لهذا العميل حتى الآن.')),
                    ),
                  )
                : Column(children: history.map((entry) {
                    final employeeUid = entry['employee_uid']?.toString() ?? '';
                    final actorUid = entry['assigned_by_uid']?.toString() ?? '';
                    final assignedAt = entry['assigned_at']?.toString();
                    final unassignedAt = entry['unassigned_at']?.toString();
                    final note = entry['assignment_note']?.toString().trim() ?? '';
                    final employeeName = employeeUid == currentUid
                        ? codexText(context, 'أنت')
                        : assigneeNames[employeeUid] ?? codexText(context, 'موظف آخر');
                    final actorName = actorUid == currentUid
                        ? codexText(context, 'أنت')
                        : assigneeNames[actorUid] ?? codexText(context, 'مسؤول آخر');
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          unassignedAt == null
                              ? Icons.person_add_alt_1_rounded
                              : Icons.person_remove_alt_1_rounded,
                        ),
                        title: Text(
                          codexText(context, 'إسناد إلى: ') + employeeName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text([
                          codexText(context, 'تاريخ الإسناد: ') + _clientDate(assignedAt),
                          codexText(context, 'بواسطة: ') + actorName,
                          if (unassignedAt != null)
                            codexText(context, 'انتهى الإسناد: ') + _clientDate(unassignedAt),
                          if (note.isNotEmpty) codexText(context, 'ملاحظة: ') + note,
                        ].join('\n')),
                        isThreeLine: unassignedAt != null || note.isNotEmpty,
                      ),
                    );
                  }).toList()),
          ),
          _DetailTile(icon: Icons.email_outlined, label: codexText(context, 'البريد الإلكتروني'), value: client.email),
          _DetailTile(icon: Icons.location_on_outlined, label: codexText(context, 'العنوان'), value: client.address),
          if (client.lastContactedAt != null)
            _DetailTile(icon: Icons.history_outlined, label: codexText(context, 'آخر تواصل'), value: _clientDate(client.lastContactedAt)),
          if (client.nextFollowUpAt != null)
            _DetailTile(icon: Icons.event_available_outlined, label: codexText(context, 'المتابعة القادمة'), value: _clientDate(client.nextFollowUpAt)),
          _DetailTile(icon: Icons.notes_outlined, label: codexText(context, 'ملاحظات'), value: client.notes),
          if (client.source == 'CODEX Sales Contact Pack')
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(codexText(context, 'بيانات فرصة البيع المستوردة'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(height: 8),
                    _DetailTile(icon: Icons.confirmation_number_outlined, label: codexText(context, 'معرّف السجل الأصلي'), value: client.customFields['lead_id']?.toString() ?? ''),
                    _DetailTile(icon: Icons.category_outlined, label: codexText(context, 'القطاع'), value: client.customFields['sector']?.toString() ?? ''),
                    _DetailTile(icon: Icons.location_city_outlined, label: codexText(context, 'المدينة'), value: client.customFields['city']?.toString() ?? ''),
                    _DetailTile(icon: Icons.verified_user_outlined, label: codexText(context, 'حالة الهاتف'), value: codexText(context, client.customFields['phone_status']?.toString() ?? 'يحتاج تحققًا يدويًا')),
                    _DetailTile(icon: Icons.chat_outlined, label: codexText(context, 'حالة WhatsApp'), value: codexText(context, client.customFields['whatsapp_status']?.toString() ?? 'غير متحقق')),
                    _DetailTile(icon: Icons.language_outlined, label: codexText(context, 'الموقع الإلكتروني'), value: client.customFields['website']?.toString() ?? ''),
                    _DetailTile(icon: Icons.link_outlined, label: codexText(context, 'روابط السوشيال'), value: client.customFields['social_links']?.toString() ?? ''),
                    _DetailTile(icon: Icons.info_outline, label: codexText(context, 'حالة الموقع'), value: client.customFields['website_status']?.toString() ?? ''),
                    _DetailTile(icon: Icons.info_outline, label: codexText(context, 'سبب التواصل'), value: client.customFields['contact_reason']?.toString() ?? ''),
                    _DetailTile(icon: Icons.lightbulb_outline, label: codexText(context, 'الاحتياج / المشكلة'), value: client.customFields['problem_or_need']?.toString() ?? ''),
                    _DetailTile(icon: Icons.code_outlined, label: codexText(context, 'خدمة CODEX المقترحة'), value: client.customFields['codex_service']?.toString() ?? ''),
                    _DetailTile(icon: Icons.payments_outlined, label: codexText(context, 'السعر المرجعي'), value: client.customFields['reference_price']?.toString() ?? ''),
                    _DetailTile(icon: Icons.campaign_outlined, label: codexText(context, 'العرض المبدئي'), value: client.customFields['proposed_offer']?.toString() ?? ''),
                    _DetailTile(icon: Icons.priority_high_rounded, label: codexText(context, 'الأولوية الأولية'), value: client.customFields['initial_priority']?.toString() ?? ''),
                    _DetailTile(icon: Icons.check_circle_outline, label: codexText(context, 'حالة التواصل في المصدر'), value: client.customFields['contact_status']?.toString() ?? codexText(context, 'لم يتم التواصل')),
                    _DetailTile(icon: Icons.arrow_forward_rounded, label: codexText(context, 'الخطوة التالية'), value: client.customFields['next_step']?.toString() ?? ''),
                    _DetailTile(icon: Icons.link_outlined, label: codexText(context, 'رابط دليل النشاط'), value: client.customFields['directory_url']?.toString() ?? ''),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: !client.isArchived && client.hasUsablePhone ? () async {
              final phone = client.phone.replaceAll(RegExp(r'[^0-9+]'), '');
              final opened = await launchUrl(Uri(scheme: 'tel', path: phone), mode: LaunchMode.externalApplication);
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق الاتصال.'))));
              }
            } : null,
            icon: const Icon(Icons.call_outlined),
            label: Text(codexText(context, 'اتصال بالعميل')),
          ),
          OutlinedButton.icon(
            onPressed: !client.isArchived &&
                    RegExp(r'^[^\\s@]+@[^\\s@]+\\.[^\\s@]+
            onPressed: !client.isArchived && canUseWhatsApp ? () => _openWhatsApp(context, ref, client) : null,
            icon: const Icon(Icons.chat),
            label: Text(!phoneCanBeVerified
                ? codexText(context, 'أضف رقمًا صالحًا أولًا')
                : importedLead && !phoneVerified
                    ? codexText(context, 'تحقق من الرقم أولًا')
                    : codexText(context, 'فتح محادثة واتساب')),
          ),
          if (!client.isArchived && importedLead && !phoneVerified && phoneCanBeVerified &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            OutlinedButton.icon(
              onPressed: () => _verifyLeadPhone(context, ref, client),
              icon: const Icon(Icons.verified_user_outlined),
              label: Text(codexText(context, 'تأكيد التحقق اليدوي من الرقم')),
            ),
          const SizedBox(height: 8),
          if (!client.isArchived &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            FilledButton.icon(onPressed: () => context.push('/clients/${client.id}/edit', extra: client), icon: const Icon(Icons.edit_outlined), label: Text(codexText(context, 'تعديل بيانات العميل'))),
          const SizedBox(height: 18),
          Text(codexText(context, 'سجل التواصل والمتابعة'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          activities.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(children: [
              Expanded(child: Text(codexText(context, 'تعذر تحميل سجل العميل. حاول تحديث الصفحة.'))),
              IconButton(
                tooltip: codexText(context, 'إعادة المحاولة'),
                onPressed: () => ref.invalidate(clientActivitiesProvider(clientId)),
                icon: const Icon(Icons.refresh),
              ),
            ]),
            data: (rows) => rows.isEmpty
                ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(codexText(context, 'لا توجد أنشطة تواصل مسجلة لهذا العميل حتى الآن.'))))
                 : ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                    final activity = rows[index];
                      final occurred = DateTime.tryParse(activity['occurred_at']?.toString() ?? '')?.toLocal();
                    final date = occurred == null ? '—' : '${occurred.day}/${occurred.month}/${occurred.year} • ${occurred.hour.toString().padLeft(2, '0')}:${occurred.minute.toString().padLeft(2, '0')}';
                    final details = (activity['description']?.toString() ?? '').trim();
                    final outcome = (activity['outcome']?.toString() ?? '').trim();
                    return Card(child: ListTile(
                      leading: Icon(
                        activity['origin'] == 'task' ? Icons.task_alt_rounded
                          : activity['origin'] == 'sales' || activity['origin'] == 'opportunity'
                            ? Icons.trending_up_rounded : Icons.history_rounded,
                      ),
                      title: Text(activity['title']?.toString() ?? codexText(context, 'نشاط تواصل'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text([date, details, if (outcome.isNotEmpty) codexText(context, 'النتيجة: ') + outcome].where((v) => v.isNotEmpty).join('\n')),
                      isThreeLine: details.isNotEmpty || outcome.isNotEmpty,
                    ));
                    },
                  ),
          ),
          const SizedBox(height: 8),
          if (policy.valueOrNull?.allows(CodexPermission.manageClients) == true)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: client.isArchived ? CodexColors.primary : Colors.red,
              ),
              onPressed: () async {
                final restoring = client.isArchived;
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(codexText(context, restoring ? 'استعادة العميل؟' : 'أرشفة العميل؟')),
                    content: Text(codexText(context, restoring
                        ? 'سيعود العميل إلى قائمة العملاء النشطين مع الاحتفاظ بكل سجلاته.'
                        : 'سيختفي العميل من القائمة النشطة، مع الاحتفاظ بالأنشطة والعقود والفواتير والدفعات وسجل التواصل.')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: Text(codexText(context, 'إلغاء')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: Text(codexText(context, restoring ? 'استعادة' : 'أرشفة')),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
                try {
                  final actions = ref.read(clientsActionsProvider);
                  if (restoring) {
                    await actions.restore(client.id);
                    ref.read(clientsShowArchivedProvider.notifier).state = false;
                  } else {
                    await actions.archive(client.id);
                  }
                  if (context.mounted) context.go('/clients');
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(codexText(context, restoring
                          ? 'تعذر استعادة العميل. تحقق من الصلاحيات وحاول مرة أخرى.'
                          : 'تعذرت أرشفة العميل. تحقق من الصلاحيات وحاول مرة أخرى.')),
                    ));
                  }
                }
              },
              icon: Icon(client.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
              label: Text(codexText(context, client.isArchived ? 'استعادة العميل' : 'أرشفة العميل')),
            ),
        ]);
      },
    )));
  }
}
String _clientDate(String? value) {
  final date = DateTime.tryParse(value ?? '')?.toLocal();
  if (date == null) return '—';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} • ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.label, required this.value});
  final IconData icon; final String label; final String value;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(leading: Icon(icon, color: CodexColors.primary), title: Text(label, style: const TextStyle(fontSize: 12, color: CodexColors.secondary)), subtitle: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w600))));
}


class _ClientDetailsHero extends StatelessWidget {
  const _ClientDetailsHero({required this.name, required this.company, required this.status});
  final String name, company, status;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = name.trim().isEmpty ? 'C' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        CircleAvatar(radius: 31, backgroundColor: CodexColors.blueTint, child: Text(initial, style: const TextStyle(color: CodexColors.primary, fontWeight: FontWeight.w900, fontSize: 23))),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'CLIENT PROFILE'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .7)),
          const SizedBox(height: 5),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          if (company.trim().isNotEmpty) ...[const SizedBox(height: 3), Text(company, style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary))],
          const SizedBox(height: 9),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(20)), child: Text(status, style: const TextStyle(color: CodexColors.primary, fontSize: 11, fontWeight: FontWeight.w800))),
        ])),
      ]),
    );
  }
}
).hasMatch(email);
    if (!validEmail) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'البريد الإلكتروني غير صالح. راجع بيانات العميل أولًا.'))),
      );
      return;
    }
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {'subject': codexText(context, 'متابعة من CODEX')},
    );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق البريد الإلكتروني.'))),
      );
    }
  }

  Future<void> _openWhatsApp(BuildContext context, WidgetRef ref, dynamic client) async {
    final phoneStatus = client.customFields['phone_status']?.toString() ?? '';
    if (client.source == 'CODEX Sales Contact Pack' && phoneStatus != 'تم التحقق يدويًا') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'رقم الهاتف منقول من دليل ولم يتم التحقق منه بعد. تحقّق منه يدويًا أولًا.'))),
      );
      return;
    }
    final rawPhone = client.phone.toString().replaceAll(RegExp(r'[^0-9+]'), '');
    var phone = rawPhone.replaceAll('+', '');
    if (phone.startsWith('00')) phone = phone.substring(2);
    if (phone.startsWith('0')) phone = '20${phone.substring(1)}';
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'رقم العميل غير صالح لفتح واتساب.'))));
      return;
    }
    var message = codexText(context, 'أهلاً ${client.name}، معك فريق CODEX. يسعدنا نتابع مع حضرتك بخصوص خدماتنا البرمجية.');
    final supabase = ref.read(supabaseClientProvider);
    if (supabase != null) {
      try {
        final rows = await supabase.from('whatsapp_templates').select('id,name,body').eq('is_active', true).order('name');
        if (rows.isNotEmpty && context.mounted) {
          final selected = await showModalBottomSheet<Map<String,dynamic>>(
            context: context,
            showDragHandle: true,
            builder: (sheetContext) => SafeArea(child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                Text(codexText(context, 'اختيار قالب الرسالة'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                const SizedBox(height: 10),
                ...rows.map((row) {
                  final item = Map<String,dynamic>.from(row);
                  return ListTile(
                    leading: const Icon(Icons.message_outlined),
                    title: Text(item['name'] as String),
                    subtitle: Text(item['body'] as String, maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(sheetContext, item),
                  );
                }),
                ListTile(
                  leading: const Icon(Icons.edit_note),
                  title: Text(codexText(context, 'رسالة ترحيب افتراضية')),
                  onTap: () => Navigator.pop(sheetContext, {'body': message}),
                ),
              ],
            )),
          );
          if (selected == null) return;
          message = (selected['body'] as String? ?? message)
              .replaceAll('{{client_name}}', client.name)
              .replaceAll('{{company}}', client.company)
              .replaceAll('{{phone}}', client.phone);
        }
      } catch (_) {
        // WhatsApp remains available with a safe default message if templates cannot load.
      }
    }
    final uri = Uri.https('wa.me', '/$phone', {'text': message});
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح واتساب على هذا الجهاز.'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clientAsync = ref.watch(clientByIdProvider(clientId));
    final policy = ref.watch(accessPolicyProvider);
    final activities = ref.watch(clientActivitiesProvider(clientId));
    final assignmentHistory = ref.watch(clientAssignmentHistoryProvider(clientId));
    final assigneeNames = ref.watch(clientAssigneeNamesProvider(clientId)).valueOrNull ?? const <String, String>{};
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: Text(codexText(context, 'تفاصيل العميل')), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())), body: clientAsync.when(
      loading: () => const CodexLoadingSkeleton(),
      error: (error, _) => Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(codexText(context, 'تعذر تحميل بيانات العميل. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => ref.invalidate(clientByIdProvider(clientId)),
            icon: const Icon(Icons.refresh),
            label: Text(codexText(context, 'إعادة المحاولة')),
          ),
        ]),
      )),
      data: (client) {
        if (client == null) return Center(child: Text(codexText(context, 'العميل غير موجود')));
        final phoneCanBeVerified = client.hasUsablePhone;
        final importedLead = client.isImportedLead;
        final phoneVerified = client.isPhoneManuallyVerified;
        final canUseWhatsApp = client.canUseWhatsApp;
        return ListView(padding: const EdgeInsets.all(16), children: [
          _ClientDetailsHero(name: client.name, company: client.company, status: client.statusLabel),
          if (client.isArchived)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Chip(
                avatar: const Icon(Icons.archive_outlined, size: 18),
                label: Text(codexText(context, 'عميل مؤرشف')),
              ),
            ),
          const SizedBox(height: 12),
          _DetailTile(icon: Icons.phone_outlined, label: codexText(context, 'رقم الهاتف'), value: client.phone),
          _DetailTile(
            icon: Icons.assignment_ind_outlined,
            label: codexText(context, 'الموظف المسؤول'),
            value: client.assignedToUserId == null
                ? codexText(context, 'غير مسند')
                : client.assignedToUserId == currentUid
                    ? codexText(context, 'أنت')
                    : assigneeNames[client.assignedToUserId] ?? codexText(context, 'موظف آخر'),
          ),
          const SizedBox(height: 8),
          Text(
            codexText(context, 'سجل إسناد العميل'),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            codexText(context, 'يظهر السجل المتاح لحسابك حسب صلاحيات الوصول.'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          assignmentHistory.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(children: [
              Expanded(child: Text(codexText(context, 'تعذر تحميل سجل الإسناد.'))),
              IconButton(
                tooltip: codexText(context, 'إعادة المحاولة'),
                onPressed: () => ref.invalidate(clientAssignmentHistoryProvider(clientId)),
                icon: const Icon(Icons.refresh),
              ),
            ]),
            data: (history) => history.isEmpty
                ? Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(codexText(context, 'لا يوجد سجل إسناد محفوظ لهذا العميل حتى الآن.')),
                    ),
                  )
                : Column(children: history.map((entry) {
                    final employeeUid = entry['employee_uid']?.toString() ?? '';
                    final actorUid = entry['assigned_by_uid']?.toString() ?? '';
                    final assignedAt = entry['assigned_at']?.toString();
                    final unassignedAt = entry['unassigned_at']?.toString();
                    final note = entry['assignment_note']?.toString().trim() ?? '';
                    final employeeName = employeeUid == currentUid
                        ? codexText(context, 'أنت')
                        : assigneeNames[employeeUid] ?? codexText(context, 'موظف آخر');
                    final actorName = actorUid == currentUid
                        ? codexText(context, 'أنت')
                        : assigneeNames[actorUid] ?? codexText(context, 'مسؤول آخر');
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          unassignedAt == null
                              ? Icons.person_add_alt_1_rounded
                              : Icons.person_remove_alt_1_rounded,
                        ),
                        title: Text(
                          codexText(context, 'إسناد إلى: ') + employeeName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text([
                          codexText(context, 'تاريخ الإسناد: ') + _clientDate(assignedAt),
                          codexText(context, 'بواسطة: ') + actorName,
                          if (unassignedAt != null)
                            codexText(context, 'انتهى الإسناد: ') + _clientDate(unassignedAt),
                          if (note.isNotEmpty) codexText(context, 'ملاحظة: ') + note,
                        ].join('\n')),
                        isThreeLine: unassignedAt != null || note.isNotEmpty,
                      ),
                    );
                  }).toList()),
          ),
          _DetailTile(icon: Icons.email_outlined, label: codexText(context, 'البريد الإلكتروني'), value: client.email),
          _DetailTile(icon: Icons.location_on_outlined, label: codexText(context, 'العنوان'), value: client.address),
          if (client.lastContactedAt != null)
            _DetailTile(icon: Icons.history_outlined, label: codexText(context, 'آخر تواصل'), value: _clientDate(client.lastContactedAt)),
          if (client.nextFollowUpAt != null)
            _DetailTile(icon: Icons.event_available_outlined, label: codexText(context, 'المتابعة القادمة'), value: _clientDate(client.nextFollowUpAt)),
          _DetailTile(icon: Icons.notes_outlined, label: codexText(context, 'ملاحظات'), value: client.notes),
          if (client.source == 'CODEX Sales Contact Pack')
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(codexText(context, 'بيانات فرصة البيع المستوردة'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(height: 8),
                    _DetailTile(icon: Icons.confirmation_number_outlined, label: codexText(context, 'معرّف السجل الأصلي'), value: client.customFields['lead_id']?.toString() ?? ''),
                    _DetailTile(icon: Icons.category_outlined, label: codexText(context, 'القطاع'), value: client.customFields['sector']?.toString() ?? ''),
                    _DetailTile(icon: Icons.location_city_outlined, label: codexText(context, 'المدينة'), value: client.customFields['city']?.toString() ?? ''),
                    _DetailTile(icon: Icons.verified_user_outlined, label: codexText(context, 'حالة الهاتف'), value: codexText(context, client.customFields['phone_status']?.toString() ?? 'يحتاج تحققًا يدويًا')),
                    _DetailTile(icon: Icons.chat_outlined, label: codexText(context, 'حالة WhatsApp'), value: codexText(context, client.customFields['whatsapp_status']?.toString() ?? 'غير متحقق')),
                    _DetailTile(icon: Icons.language_outlined, label: codexText(context, 'الموقع الإلكتروني'), value: client.customFields['website']?.toString() ?? ''),
                    _DetailTile(icon: Icons.link_outlined, label: codexText(context, 'روابط السوشيال'), value: client.customFields['social_links']?.toString() ?? ''),
                    _DetailTile(icon: Icons.info_outline, label: codexText(context, 'حالة الموقع'), value: client.customFields['website_status']?.toString() ?? ''),
                    _DetailTile(icon: Icons.info_outline, label: codexText(context, 'سبب التواصل'), value: client.customFields['contact_reason']?.toString() ?? ''),
                    _DetailTile(icon: Icons.lightbulb_outline, label: codexText(context, 'الاحتياج / المشكلة'), value: client.customFields['problem_or_need']?.toString() ?? ''),
                    _DetailTile(icon: Icons.code_outlined, label: codexText(context, 'خدمة CODEX المقترحة'), value: client.customFields['codex_service']?.toString() ?? ''),
                    _DetailTile(icon: Icons.payments_outlined, label: codexText(context, 'السعر المرجعي'), value: client.customFields['reference_price']?.toString() ?? ''),
                    _DetailTile(icon: Icons.campaign_outlined, label: codexText(context, 'العرض المبدئي'), value: client.customFields['proposed_offer']?.toString() ?? ''),
                    _DetailTile(icon: Icons.priority_high_rounded, label: codexText(context, 'الأولوية الأولية'), value: client.customFields['initial_priority']?.toString() ?? ''),
                    _DetailTile(icon: Icons.check_circle_outline, label: codexText(context, 'حالة التواصل في المصدر'), value: client.customFields['contact_status']?.toString() ?? codexText(context, 'لم يتم التواصل')),
                    _DetailTile(icon: Icons.arrow_forward_rounded, label: codexText(context, 'الخطوة التالية'), value: client.customFields['next_step']?.toString() ?? ''),
                    _DetailTile(icon: Icons.link_outlined, label: codexText(context, 'رابط دليل النشاط'), value: client.customFields['directory_url']?.toString() ?? ''),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: !client.isArchived && client.hasUsablePhone ? () async {
              final phone = client.phone.replaceAll(RegExp(r'[^0-9+]'), '');
              final opened = await launchUrl(Uri(scheme: 'tel', path: phone), mode: LaunchMode.externalApplication);
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق الاتصال.'))));
              }
            } : null,
            icon: const Icon(Icons.call_outlined),
            label: Text(codexText(context, 'اتصال بالعميل')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16845B)),
            onPressed: !client.isArchived && canUseWhatsApp ? () => _openWhatsApp(context, ref, client) : null,
            icon: const Icon(Icons.chat),
            label: Text(!phoneCanBeVerified
                ? codexText(context, 'أضف رقمًا صالحًا أولًا')
                : importedLead && !phoneVerified
                    ? codexText(context, 'تحقق من الرقم أولًا')
                    : codexText(context, 'فتح محادثة واتساب')),
          ),
          if (!client.isArchived && importedLead && !phoneVerified && phoneCanBeVerified &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            OutlinedButton.icon(
              onPressed: () => _verifyLeadPhone(context, ref, client),
              icon: const Icon(Icons.verified_user_outlined),
              label: Text(codexText(context, 'تأكيد التحقق اليدوي من الرقم')),
            ),
          const SizedBox(height: 8),
          if (!client.isArchived &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            FilledButton.icon(onPressed: () => context.push('/clients/${client.id}/edit', extra: client), icon: const Icon(Icons.edit_outlined), label: Text(codexText(context, 'تعديل بيانات العميل'))),
          const SizedBox(height: 18),
          Text(codexText(context, 'سجل التواصل والمتابعة'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          activities.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(children: [
              Expanded(child: Text(codexText(context, 'تعذر تحميل سجل العميل. حاول تحديث الصفحة.'))),
              IconButton(
                tooltip: codexText(context, 'إعادة المحاولة'),
                onPressed: () => ref.invalidate(clientActivitiesProvider(clientId)),
                icon: const Icon(Icons.refresh),
              ),
            ]),
            data: (rows) => rows.isEmpty
                ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(codexText(context, 'لا توجد أنشطة تواصل مسجلة لهذا العميل حتى الآن.'))))
                 : ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                    final activity = rows[index];
                      final occurred = DateTime.tryParse(activity['occurred_at']?.toString() ?? '')?.toLocal();
                    final date = occurred == null ? '—' : '${occurred.day}/${occurred.month}/${occurred.year} • ${occurred.hour.toString().padLeft(2, '0')}:${occurred.minute.toString().padLeft(2, '0')}';
                    final details = (activity['description']?.toString() ?? '').trim();
                    final outcome = (activity['outcome']?.toString() ?? '').trim();
                    return Card(child: ListTile(
                      leading: Icon(
                        activity['origin'] == 'task' ? Icons.task_alt_rounded
                          : activity['origin'] == 'sales' || activity['origin'] == 'opportunity'
                            ? Icons.trending_up_rounded : Icons.history_rounded,
                      ),
                      title: Text(activity['title']?.toString() ?? codexText(context, 'نشاط تواصل'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text([date, details, if (outcome.isNotEmpty) codexText(context, 'النتيجة: ') + outcome].where((v) => v.isNotEmpty).join('\n')),
                      isThreeLine: details.isNotEmpty || outcome.isNotEmpty,
                    ));
                    },
                  ),
          ),
          const SizedBox(height: 8),
          if (policy.valueOrNull?.allows(CodexPermission.manageClients) == true)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: client.isArchived ? CodexColors.primary : Colors.red,
              ),
              onPressed: () async {
                final restoring = client.isArchived;
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(codexText(context, restoring ? 'استعادة العميل؟' : 'أرشفة العميل؟')),
                    content: Text(codexText(context, restoring
                        ? 'سيعود العميل إلى قائمة العملاء النشطين مع الاحتفاظ بكل سجلاته.'
                        : 'سيختفي العميل من القائمة النشطة، مع الاحتفاظ بالأنشطة والعقود والفواتير والدفعات وسجل التواصل.')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: Text(codexText(context, 'إلغاء')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: Text(codexText(context, restoring ? 'استعادة' : 'أرشفة')),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
                try {
                  final actions = ref.read(clientsActionsProvider);
                  if (restoring) {
                    await actions.restore(client.id);
                    ref.read(clientsShowArchivedProvider.notifier).state = false;
                  } else {
                    await actions.archive(client.id);
                  }
                  if (context.mounted) context.go('/clients');
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(codexText(context, restoring
                          ? 'تعذر استعادة العميل. تحقق من الصلاحيات وحاول مرة أخرى.'
                          : 'تعذرت أرشفة العميل. تحقق من الصلاحيات وحاول مرة أخرى.')),
                    ));
                  }
                }
              },
              icon: Icon(client.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
              label: Text(codexText(context, client.isArchived ? 'استعادة العميل' : 'أرشفة العميل')),
            ),
        ]);
      },
    )));
  }
}
String _clientDate(String? value) {
  final date = DateTime.tryParse(value ?? '')?.toLocal();
  if (date == null) return '—';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} • ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.label, required this.value});
  final IconData icon; final String label; final String value;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(leading: Icon(icon, color: CodexColors.primary), title: Text(label, style: const TextStyle(fontSize: 12, color: CodexColors.secondary)), subtitle: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w600))));
}


class _ClientDetailsHero extends StatelessWidget {
  const _ClientDetailsHero({required this.name, required this.company, required this.status});
  final String name, company, status;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = name.trim().isEmpty ? 'C' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        CircleAvatar(radius: 31, backgroundColor: CodexColors.blueTint, child: Text(initial, style: const TextStyle(color: CodexColors.primary, fontWeight: FontWeight.w900, fontSize: 23))),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'CLIENT PROFILE'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .7)),
          const SizedBox(height: 5),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          if (company.trim().isNotEmpty) ...[const SizedBox(height: 3), Text(company, style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary))],
          const SizedBox(height: 9),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(20)), child: Text(status, style: const TextStyle(color: CodexColors.primary, fontSize: 11, fontWeight: FontWeight.w800))),
        ])),
      ]),
    );
  }
}
).hasMatch(client.email.trim())
                ? () => _openClientEmail(context, client)
                : null,
            icon: const Icon(Icons.email_outlined),
            label: Text(codexText(context, 'إرسال بريد إلكتروني')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16845B)),
            onPressed: !client.isArchived && canUseWhatsApp ? () => _openWhatsApp(context, ref, client) : null,
            icon: const Icon(Icons.chat),
            label: Text(!phoneCanBeVerified
                ? codexText(context, 'أضف رقمًا صالحًا أولًا')
                : importedLead && !phoneVerified
                    ? codexText(context, 'تحقق من الرقم أولًا')
                    : codexText(context, 'فتح محادثة واتساب')),
          ),
          if (!client.isArchived && importedLead && !phoneVerified && phoneCanBeVerified &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            OutlinedButton.icon(
              onPressed: () => _verifyLeadPhone(context, ref, client),
              icon: const Icon(Icons.verified_user_outlined),
              label: Text(codexText(context, 'تأكيد التحقق اليدوي من الرقم')),
            ),
          const SizedBox(height: 8),
          if (!client.isArchived &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            FilledButton.icon(onPressed: () => context.push('/clients/${client.id}/edit', extra: client), icon: const Icon(Icons.edit_outlined), label: Text(codexText(context, 'تعديل بيانات العميل'))),
          const SizedBox(height: 18),
          Text(codexText(context, 'سجل التواصل والمتابعة'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          activities.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(children: [
              Expanded(child: Text(codexText(context, 'تعذر تحميل سجل العميل. حاول تحديث الصفحة.'))),
              IconButton(
                tooltip: codexText(context, 'إعادة المحاولة'),
                onPressed: () => ref.invalidate(clientActivitiesProvider(clientId)),
                icon: const Icon(Icons.refresh),
              ),
            ]),
            data: (rows) => rows.isEmpty
                ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(codexText(context, 'لا توجد أنشطة تواصل مسجلة لهذا العميل حتى الآن.'))))
                 : ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                    final activity = rows[index];
                      final occurred = DateTime.tryParse(activity['occurred_at']?.toString() ?? '')?.toLocal();
                    final date = occurred == null ? '—' : '${occurred.day}/${occurred.month}/${occurred.year} • ${occurred.hour.toString().padLeft(2, '0')}:${occurred.minute.toString().padLeft(2, '0')}';
                    final details = (activity['description']?.toString() ?? '').trim();
                    final outcome = (activity['outcome']?.toString() ?? '').trim();
                    return Card(child: ListTile(
                      leading: Icon(
                        activity['origin'] == 'task' ? Icons.task_alt_rounded
                          : activity['origin'] == 'sales' || activity['origin'] == 'opportunity'
                            ? Icons.trending_up_rounded : Icons.history_rounded,
                      ),
                      title: Text(activity['title']?.toString() ?? codexText(context, 'نشاط تواصل'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text([date, details, if (outcome.isNotEmpty) codexText(context, 'النتيجة: ') + outcome].where((v) => v.isNotEmpty).join('\n')),
                      isThreeLine: details.isNotEmpty || outcome.isNotEmpty,
                    ));
                    },
                  ),
          ),
          const SizedBox(height: 8),
          if (policy.valueOrNull?.allows(CodexPermission.manageClients) == true)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: client.isArchived ? CodexColors.primary : Colors.red,
              ),
              onPressed: () async {
                final restoring = client.isArchived;
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(codexText(context, restoring ? 'استعادة العميل؟' : 'أرشفة العميل؟')),
                    content: Text(codexText(context, restoring
                        ? 'سيعود العميل إلى قائمة العملاء النشطين مع الاحتفاظ بكل سجلاته.'
                        : 'سيختفي العميل من القائمة النشطة، مع الاحتفاظ بالأنشطة والعقود والفواتير والدفعات وسجل التواصل.')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: Text(codexText(context, 'إلغاء')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: Text(codexText(context, restoring ? 'استعادة' : 'أرشفة')),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
                try {
                  final actions = ref.read(clientsActionsProvider);
                  if (restoring) {
                    await actions.restore(client.id);
                    ref.read(clientsShowArchivedProvider.notifier).state = false;
                  } else {
                    await actions.archive(client.id);
                  }
                  if (context.mounted) context.go('/clients');
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(codexText(context, restoring
                          ? 'تعذر استعادة العميل. تحقق من الصلاحيات وحاول مرة أخرى.'
                          : 'تعذرت أرشفة العميل. تحقق من الصلاحيات وحاول مرة أخرى.')),
                    ));
                  }
                }
              },
              icon: Icon(client.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
              label: Text(codexText(context, client.isArchived ? 'استعادة العميل' : 'أرشفة العميل')),
            ),
        ]);
      },
    )));
  }
}
String _clientDate(String? value) {
  final date = DateTime.tryParse(value ?? '')?.toLocal();
  if (date == null) return '—';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} • ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.label, required this.value});
  final IconData icon; final String label; final String value;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(leading: Icon(icon, color: CodexColors.primary), title: Text(label, style: const TextStyle(fontSize: 12, color: CodexColors.secondary)), subtitle: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w600))));
}


class _ClientDetailsHero extends StatelessWidget {
  const _ClientDetailsHero({required this.name, required this.company, required this.status});
  final String name, company, status;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = name.trim().isEmpty ? 'C' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        CircleAvatar(radius: 31, backgroundColor: CodexColors.blueTint, child: Text(initial, style: const TextStyle(color: CodexColors.primary, fontWeight: FontWeight.w900, fontSize: 23))),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'CLIENT PROFILE'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .7)),
          const SizedBox(height: 5),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          if (company.trim().isNotEmpty) ...[const SizedBox(height: 3), Text(company, style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary))],
          const SizedBox(height: 9),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(20)), child: Text(status, style: const TextStyle(color: CodexColors.primary, fontSize: 11, fontWeight: FontWeight.w800))),
        ])),
      ]),
    );
  }
}
).hasMatch(email);
    if (!validEmail) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'البريد الإلكتروني غير صالح. راجع بيانات العميل أولًا.'))),
      );
      return;
    }
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {'subject': codexText(context, 'متابعة من CODEX')},
    );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق البريد الإلكتروني.'))),
      );
    }
  }

  Future<void> _openWhatsApp(BuildContext context, WidgetRef ref, dynamic client) async {
    final phoneStatus = client.customFields['phone_status']?.toString() ?? '';
    if (client.source == 'CODEX Sales Contact Pack' && phoneStatus != 'تم التحقق يدويًا') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'رقم الهاتف منقول من دليل ولم يتم التحقق منه بعد. تحقّق منه يدويًا أولًا.'))),
      );
      return;
    }
    final rawPhone = client.phone.toString().replaceAll(RegExp(r'[^0-9+]'), '');
    var phone = rawPhone.replaceAll('+', '');
    if (phone.startsWith('00')) phone = phone.substring(2);
    if (phone.startsWith('0')) phone = '20${phone.substring(1)}';
    if (phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'رقم العميل غير صالح لفتح واتساب.'))));
      return;
    }
    var message = codexText(context, 'أهلاً ${client.name}، معك فريق CODEX. يسعدنا نتابع مع حضرتك بخصوص خدماتنا البرمجية.');
    final supabase = ref.read(supabaseClientProvider);
    if (supabase != null) {
      try {
        final rows = await supabase.from('whatsapp_templates').select('id,name,body').eq('is_active', true).order('name');
        if (rows.isNotEmpty && context.mounted) {
          final selected = await showModalBottomSheet<Map<String,dynamic>>(
            context: context,
            showDragHandle: true,
            builder: (sheetContext) => SafeArea(child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: [
                Text(codexText(context, 'اختيار قالب الرسالة'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                const SizedBox(height: 10),
                ...rows.map((row) {
                  final item = Map<String,dynamic>.from(row);
                  return ListTile(
                    leading: const Icon(Icons.message_outlined),
                    title: Text(item['name'] as String),
                    subtitle: Text(item['body'] as String, maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(sheetContext, item),
                  );
                }),
                ListTile(
                  leading: const Icon(Icons.edit_note),
                  title: Text(codexText(context, 'رسالة ترحيب افتراضية')),
                  onTap: () => Navigator.pop(sheetContext, {'body': message}),
                ),
              ],
            )),
          );
          if (selected == null) return;
          message = (selected['body'] as String? ?? message)
              .replaceAll('{{client_name}}', client.name)
              .replaceAll('{{company}}', client.company)
              .replaceAll('{{phone}}', client.phone);
        }
      } catch (_) {
        // WhatsApp remains available with a safe default message if templates cannot load.
      }
    }
    final uri = Uri.https('wa.me', '/$phone', {'text': message});
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح واتساب على هذا الجهاز.'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clientAsync = ref.watch(clientByIdProvider(clientId));
    final policy = ref.watch(accessPolicyProvider);
    final activities = ref.watch(clientActivitiesProvider(clientId));
    final assignmentHistory = ref.watch(clientAssignmentHistoryProvider(clientId));
    final assigneeNames = ref.watch(clientAssigneeNamesProvider(clientId)).valueOrNull ?? const <String, String>{};
    final currentUid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(textDirection: Directionality.of(context), child: Scaffold(appBar: AppBar(title: Text(codexText(context, 'تفاصيل العميل')), leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop())), body: clientAsync.when(
      loading: () => const CodexLoadingSkeleton(),
      error: (error, _) => Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(codexText(context, 'تعذر تحميل بيانات العميل. تحقق من اتصالك وصلاحياتك ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => ref.invalidate(clientByIdProvider(clientId)),
            icon: const Icon(Icons.refresh),
            label: Text(codexText(context, 'إعادة المحاولة')),
          ),
        ]),
      )),
      data: (client) {
        if (client == null) return Center(child: Text(codexText(context, 'العميل غير موجود')));
        final phoneCanBeVerified = client.hasUsablePhone;
        final importedLead = client.isImportedLead;
        final phoneVerified = client.isPhoneManuallyVerified;
        final canUseWhatsApp = client.canUseWhatsApp;
        return ListView(padding: const EdgeInsets.all(16), children: [
          _ClientDetailsHero(name: client.name, company: client.company, status: client.statusLabel),
          if (client.isArchived)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Chip(
                avatar: const Icon(Icons.archive_outlined, size: 18),
                label: Text(codexText(context, 'عميل مؤرشف')),
              ),
            ),
          const SizedBox(height: 12),
          _DetailTile(icon: Icons.phone_outlined, label: codexText(context, 'رقم الهاتف'), value: client.phone),
          _DetailTile(
            icon: Icons.assignment_ind_outlined,
            label: codexText(context, 'الموظف المسؤول'),
            value: client.assignedToUserId == null
                ? codexText(context, 'غير مسند')
                : client.assignedToUserId == currentUid
                    ? codexText(context, 'أنت')
                    : assigneeNames[client.assignedToUserId] ?? codexText(context, 'موظف آخر'),
          ),
          const SizedBox(height: 8),
          Text(
            codexText(context, 'سجل إسناد العميل'),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(
            codexText(context, 'يظهر السجل المتاح لحسابك حسب صلاحيات الوصول.'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          assignmentHistory.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(children: [
              Expanded(child: Text(codexText(context, 'تعذر تحميل سجل الإسناد.'))),
              IconButton(
                tooltip: codexText(context, 'إعادة المحاولة'),
                onPressed: () => ref.invalidate(clientAssignmentHistoryProvider(clientId)),
                icon: const Icon(Icons.refresh),
              ),
            ]),
            data: (history) => history.isEmpty
                ? Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(codexText(context, 'لا يوجد سجل إسناد محفوظ لهذا العميل حتى الآن.')),
                    ),
                  )
                : Column(children: history.map((entry) {
                    final employeeUid = entry['employee_uid']?.toString() ?? '';
                    final actorUid = entry['assigned_by_uid']?.toString() ?? '';
                    final assignedAt = entry['assigned_at']?.toString();
                    final unassignedAt = entry['unassigned_at']?.toString();
                    final note = entry['assignment_note']?.toString().trim() ?? '';
                    final employeeName = employeeUid == currentUid
                        ? codexText(context, 'أنت')
                        : assigneeNames[employeeUid] ?? codexText(context, 'موظف آخر');
                    final actorName = actorUid == currentUid
                        ? codexText(context, 'أنت')
                        : assigneeNames[actorUid] ?? codexText(context, 'مسؤول آخر');
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          unassignedAt == null
                              ? Icons.person_add_alt_1_rounded
                              : Icons.person_remove_alt_1_rounded,
                        ),
                        title: Text(
                          codexText(context, 'إسناد إلى: ') + employeeName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text([
                          codexText(context, 'تاريخ الإسناد: ') + _clientDate(assignedAt),
                          codexText(context, 'بواسطة: ') + actorName,
                          if (unassignedAt != null)
                            codexText(context, 'انتهى الإسناد: ') + _clientDate(unassignedAt),
                          if (note.isNotEmpty) codexText(context, 'ملاحظة: ') + note,
                        ].join('\n')),
                        isThreeLine: unassignedAt != null || note.isNotEmpty,
                      ),
                    );
                  }).toList()),
          ),
          _DetailTile(icon: Icons.email_outlined, label: codexText(context, 'البريد الإلكتروني'), value: client.email),
          _DetailTile(icon: Icons.location_on_outlined, label: codexText(context, 'العنوان'), value: client.address),
          if (client.lastContactedAt != null)
            _DetailTile(icon: Icons.history_outlined, label: codexText(context, 'آخر تواصل'), value: _clientDate(client.lastContactedAt)),
          if (client.nextFollowUpAt != null)
            _DetailTile(icon: Icons.event_available_outlined, label: codexText(context, 'المتابعة القادمة'), value: _clientDate(client.nextFollowUpAt)),
          _DetailTile(icon: Icons.notes_outlined, label: codexText(context, 'ملاحظات'), value: client.notes),
          if (client.source == 'CODEX Sales Contact Pack')
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(codexText(context, 'بيانات فرصة البيع المستوردة'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(height: 8),
                    _DetailTile(icon: Icons.confirmation_number_outlined, label: codexText(context, 'معرّف السجل الأصلي'), value: client.customFields['lead_id']?.toString() ?? ''),
                    _DetailTile(icon: Icons.category_outlined, label: codexText(context, 'القطاع'), value: client.customFields['sector']?.toString() ?? ''),
                    _DetailTile(icon: Icons.location_city_outlined, label: codexText(context, 'المدينة'), value: client.customFields['city']?.toString() ?? ''),
                    _DetailTile(icon: Icons.verified_user_outlined, label: codexText(context, 'حالة الهاتف'), value: codexText(context, client.customFields['phone_status']?.toString() ?? 'يحتاج تحققًا يدويًا')),
                    _DetailTile(icon: Icons.chat_outlined, label: codexText(context, 'حالة WhatsApp'), value: codexText(context, client.customFields['whatsapp_status']?.toString() ?? 'غير متحقق')),
                    _DetailTile(icon: Icons.language_outlined, label: codexText(context, 'الموقع الإلكتروني'), value: client.customFields['website']?.toString() ?? ''),
                    _DetailTile(icon: Icons.link_outlined, label: codexText(context, 'روابط السوشيال'), value: client.customFields['social_links']?.toString() ?? ''),
                    _DetailTile(icon: Icons.info_outline, label: codexText(context, 'حالة الموقع'), value: client.customFields['website_status']?.toString() ?? ''),
                    _DetailTile(icon: Icons.info_outline, label: codexText(context, 'سبب التواصل'), value: client.customFields['contact_reason']?.toString() ?? ''),
                    _DetailTile(icon: Icons.lightbulb_outline, label: codexText(context, 'الاحتياج / المشكلة'), value: client.customFields['problem_or_need']?.toString() ?? ''),
                    _DetailTile(icon: Icons.code_outlined, label: codexText(context, 'خدمة CODEX المقترحة'), value: client.customFields['codex_service']?.toString() ?? ''),
                    _DetailTile(icon: Icons.payments_outlined, label: codexText(context, 'السعر المرجعي'), value: client.customFields['reference_price']?.toString() ?? ''),
                    _DetailTile(icon: Icons.campaign_outlined, label: codexText(context, 'العرض المبدئي'), value: client.customFields['proposed_offer']?.toString() ?? ''),
                    _DetailTile(icon: Icons.priority_high_rounded, label: codexText(context, 'الأولوية الأولية'), value: client.customFields['initial_priority']?.toString() ?? ''),
                    _DetailTile(icon: Icons.check_circle_outline, label: codexText(context, 'حالة التواصل في المصدر'), value: client.customFields['contact_status']?.toString() ?? codexText(context, 'لم يتم التواصل')),
                    _DetailTile(icon: Icons.arrow_forward_rounded, label: codexText(context, 'الخطوة التالية'), value: client.customFields['next_step']?.toString() ?? ''),
                    _DetailTile(icon: Icons.link_outlined, label: codexText(context, 'رابط دليل النشاط'), value: client.customFields['directory_url']?.toString() ?? ''),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: !client.isArchived && client.hasUsablePhone ? () async {
              final phone = client.phone.replaceAll(RegExp(r'[^0-9+]'), '');
              final opened = await launchUrl(Uri(scheme: 'tel', path: phone), mode: LaunchMode.externalApplication);
              if (!opened && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر فتح تطبيق الاتصال.'))));
              }
            } : null,
            icon: const Icon(Icons.call_outlined),
            label: Text(codexText(context, 'اتصال بالعميل')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16845B)),
            onPressed: !client.isArchived && canUseWhatsApp ? () => _openWhatsApp(context, ref, client) : null,
            icon: const Icon(Icons.chat),
            label: Text(!phoneCanBeVerified
                ? codexText(context, 'أضف رقمًا صالحًا أولًا')
                : importedLead && !phoneVerified
                    ? codexText(context, 'تحقق من الرقم أولًا')
                    : codexText(context, 'فتح محادثة واتساب')),
          ),
          if (!client.isArchived && importedLead && !phoneVerified && phoneCanBeVerified &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            OutlinedButton.icon(
              onPressed: () => _verifyLeadPhone(context, ref, client),
              icon: const Icon(Icons.verified_user_outlined),
              label: Text(codexText(context, 'تأكيد التحقق اليدوي من الرقم')),
            ),
          const SizedBox(height: 8),
          if (!client.isArchived &&
              (policy.valueOrNull?.allows(CodexPermission.manageClients) == true ||
               policy.valueOrNull?.allows(CodexPermission.updateAssignedClients) == true))
            FilledButton.icon(onPressed: () => context.push('/clients/${client.id}/edit', extra: client), icon: const Icon(Icons.edit_outlined), label: Text(codexText(context, 'تعديل بيانات العميل'))),
          const SizedBox(height: 18),
          Text(codexText(context, 'سجل التواصل والمتابعة'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          activities.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(children: [
              Expanded(child: Text(codexText(context, 'تعذر تحميل سجل العميل. حاول تحديث الصفحة.'))),
              IconButton(
                tooltip: codexText(context, 'إعادة المحاولة'),
                onPressed: () => ref.invalidate(clientActivitiesProvider(clientId)),
                icon: const Icon(Icons.refresh),
              ),
            ]),
            data: (rows) => rows.isEmpty
                ? Card(child: Padding(padding: const EdgeInsets.all(16), child: Text(codexText(context, 'لا توجد أنشطة تواصل مسجلة لهذا العميل حتى الآن.'))))
                 : ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                    final activity = rows[index];
                      final occurred = DateTime.tryParse(activity['occurred_at']?.toString() ?? '')?.toLocal();
                    final date = occurred == null ? '—' : '${occurred.day}/${occurred.month}/${occurred.year} • ${occurred.hour.toString().padLeft(2, '0')}:${occurred.minute.toString().padLeft(2, '0')}';
                    final details = (activity['description']?.toString() ?? '').trim();
                    final outcome = (activity['outcome']?.toString() ?? '').trim();
                    return Card(child: ListTile(
                      leading: Icon(
                        activity['origin'] == 'task' ? Icons.task_alt_rounded
                          : activity['origin'] == 'sales' || activity['origin'] == 'opportunity'
                            ? Icons.trending_up_rounded : Icons.history_rounded,
                      ),
                      title: Text(activity['title']?.toString() ?? codexText(context, 'نشاط تواصل'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text([date, details, if (outcome.isNotEmpty) codexText(context, 'النتيجة: ') + outcome].where((v) => v.isNotEmpty).join('\n')),
                      isThreeLine: details.isNotEmpty || outcome.isNotEmpty,
                    ));
                    },
                  ),
          ),
          const SizedBox(height: 8),
          if (policy.valueOrNull?.allows(CodexPermission.manageClients) == true)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: client.isArchived ? CodexColors.primary : Colors.red,
              ),
              onPressed: () async {
                final restoring = client.isArchived;
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(codexText(context, restoring ? 'استعادة العميل؟' : 'أرشفة العميل؟')),
                    content: Text(codexText(context, restoring
                        ? 'سيعود العميل إلى قائمة العملاء النشطين مع الاحتفاظ بكل سجلاته.'
                        : 'سيختفي العميل من القائمة النشطة، مع الاحتفاظ بالأنشطة والعقود والفواتير والدفعات وسجل التواصل.')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: Text(codexText(context, 'إلغاء')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: Text(codexText(context, restoring ? 'استعادة' : 'أرشفة')),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
                try {
                  final actions = ref.read(clientsActionsProvider);
                  if (restoring) {
                    await actions.restore(client.id);
                    ref.read(clientsShowArchivedProvider.notifier).state = false;
                  } else {
                    await actions.archive(client.id);
                  }
                  if (context.mounted) context.go('/clients');
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(codexText(context, restoring
                          ? 'تعذر استعادة العميل. تحقق من الصلاحيات وحاول مرة أخرى.'
                          : 'تعذرت أرشفة العميل. تحقق من الصلاحيات وحاول مرة أخرى.')),
                    ));
                  }
                }
              },
              icon: Icon(client.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
              label: Text(codexText(context, client.isArchived ? 'استعادة العميل' : 'أرشفة العميل')),
            ),
        ]);
      },
    )));
  }
}
String _clientDate(String? value) {
  final date = DateTime.tryParse(value ?? '')?.toLocal();
  if (date == null) return '—';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} • ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.label, required this.value});
  final IconData icon; final String label; final String value;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(leading: Icon(icon, color: CodexColors.primary), title: Text(label, style: const TextStyle(fontSize: 12, color: CodexColors.secondary)), subtitle: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w600))));
}


class _ClientDetailsHero extends StatelessWidget {
  const _ClientDetailsHero({required this.name, required this.company, required this.status});
  final String name, company, status;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initial = name.trim().isEmpty ? 'C' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: CodexColors.border)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        CircleAvatar(radius: 31, backgroundColor: CodexColors.blueTint, child: Text(initial, style: const TextStyle(color: CodexColors.primary, fontWeight: FontWeight.w900, fontSize: 23))),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'CLIENT PROFILE'), style: theme.textTheme.labelSmall?.copyWith(color: CodexColors.primary, fontWeight: FontWeight.w900, letterSpacing: .7)),
          const SizedBox(height: 5),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          if (company.trim().isNotEmpty) ...[const SizedBox(height: 3), Text(company, style: theme.textTheme.bodyMedium?.copyWith(color: CodexColors.secondary))],
          const SizedBox(height: 9),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: CodexColors.blueTint, borderRadius: BorderRadius.circular(20)), child: Text(status, style: const TextStyle(color: CodexColors.primary, fontSize: 11, fontWeight: FontWeight.w800))),
        ])),
      ]),
    );
  }
}
