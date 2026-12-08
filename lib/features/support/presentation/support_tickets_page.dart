import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class SupportTicketsPage extends ConsumerStatefulWidget {
  const SupportTicketsPage({super.key});

  @override
  ConsumerState<SupportTicketsPage> createState() => _SupportTicketsPageState();
}

class _SupportTicketsPageState extends ConsumerState<SupportTicketsPage> {
  late Future<List<Map<String, dynamic>>> _tickets;
  String _filter = 'all';

  static const _statuses = <String, String>{
    'open': 'مفتوحة',
    'in_progress': 'قيد التنفيذ',
    'waiting_client': 'بانتظار العميل',
    'resolved': 'تم الحل',
    'closed': 'مغلقة',
  };
  static const _priorities = <String, String>{
    'low': 'منخفضة',
    'medium': 'متوسطة',
    'high': 'عالية',
    'urgent': 'عاجلة',
  };

  @override
  void initState() {
    super.initState();
    _tickets = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('Supabase غير متصل');
    final rows = await client
        .from('support_tickets')
        .select('id,ticket_number,client_id,project_id,title,description,category,priority,status,assigned_to_uid,created_by_uid,resolution_note,resolved_at,created_at,updated_at')
        .order('created_at', ascending: false)
        .limit(150);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  void _refresh() => setState(() => _tickets = _load());

  Future<void> _createTicket() async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null) return;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _TicketFormDialog(),
    );
    if (data == null || !mounted) return;
    try {
      await client.from('support_tickets').insert({
        ...data,
        'created_by_uid': uid,
      });
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إنشاء تذكرة الدعم بنجاح')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إنشاء التذكرة: $error')),
        );
      }
    }
  }

  Future<void> _updateTicket(Map<String, dynamic> ticket) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    final statusController = ValueNotifier<String>(
      ticket['status'] as String? ?? 'open',
    );
    final noteController = TextEditingController(
      text: ticket['resolution_note'] as String? ?? '',
    );
    try {
      final result = await showDialog<Map<String, String>>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('تحديث التذكرة #${ticket['ticket_number']}'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<String>(
                    valueListenable: statusController,
                    builder: (context, value, _) => DropdownButtonFormField<String>(
                      initialValue: value,
                      decoration: const InputDecoration(labelText: 'الحالة'),
                      items: _statuses.entries.map((entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      )).toList(),
                      onChanged: (next) {
                        if (next != null) statusController.value = next;
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة الحل أو التحديث',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, {
                  'status': statusController.value,
                  'resolution_note': noteController.text.trim(),
                }),
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      );
      if (result == null) return;
      final now = DateTime.now().toUtc().toIso8601String();
      await client.from('support_tickets').update({
        ...result,
        'resolved_at': result['status'] == 'resolved' || result['status'] == 'closed'
            ? now
            : null,
        'updated_at': now,
      }).eq('id', ticket['id']);
      _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث التذكرة: $error')),
        );
      }
    } finally {
      statusController.dispose();
      noteController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageTickets) ?? false;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('تذاكر الدعم الفني'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _createTicket,
          icon: const Icon(Icons.add),
          label: const Text('تذكرة جديدة'),
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _tickets,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.support_agent, size: 42),
                      const SizedBox(height: 12),
                      const Text('تعذر تحميل تذاكر الدعم'),
                      const SizedBox(height: 8),
                      Text(
                        '${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      TextButton(
                        onPressed: _refresh,
                        child: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final all = snapshot.data ?? [];
            final filtered = _filter == 'all'
                ? all
                : all.where((ticket) => ticket['status'] == _filter).toList();
            final open = all.where((t) => t['status'] == 'open' || t['status'] == 'in_progress').length;
            final urgent = all.where((t) => t['priority'] == 'urgent' && t['status'] != 'resolved' && t['status'] != 'closed').length;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF08172E), Color(0xFF164A91), Color(0xFF087FC3)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('مركز خدمة العملاء', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                            SizedBox(height: 5),
                            Text('تابع المشكلات والطلبات حتى إغلاقها.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 11)),
                          ],
                        ),
                      ),
                      const Icon(Icons.support_agent_rounded, color: Colors.white, size: 38),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _TicketMetric(label: 'كل التذاكر', value: all.length.toString())),
                    const SizedBox(width: 8),
                    Expanded(child: _TicketMetric(label: 'قيد المتابعة', value: open.toString())),
                    const SizedBox(width: 8),
                    Expanded(child: _TicketMetric(label: 'عاجلة', value: urgent.toString())),
                  ],
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip('all', 'الكل'),
                      for (final entry in _statuses.entries) _filterChip(entry.key, entry.value),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 42),
                    child: Center(child: Text('لا توجد تذاكر في هذا التصنيف حتى الآن')),
                  )
                else
                  for (final ticket in filtered) _ticketCard(ticket, canManage),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _filterChip(String value, String label) => Padding(
    padding: const EdgeInsets.only(left: 7),
    child: ChoiceChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    ),
  );

  Widget _ticketCard(Map<String, dynamic> ticket, bool canManage) {
    final status = ticket['status'] as String? ?? 'open';
    final priority = ticket['priority'] as String? ?? 'medium';
    final color = priority == 'urgent' || priority == 'high'
        ? Colors.red
        : priority == 'medium' ? Colors.orange : Colors.green;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '#${ticket['ticket_number']} • ${ticket['title']}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(_priorities[priority] ?? priority, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(ticket['description'] as String? ?? '', maxLines: 3, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(label: Text(_statuses[status] ?? status), visualDensity: VisualDensity.compact),
                Chip(label: Text(ticket['category'] as String? ?? 'عام'), visualDensity: VisualDensity.compact),
                if (ticket['created_at'] != null)
                  Chip(label: Text((ticket['created_at'] as String).substring(0, 10)), visualDensity: VisualDensity.compact),
              ],
            ),
            if ((ticket['resolution_note'] as String?)?.isNotEmpty == true) ...[
              const Divider(),
              Text('آخر تحديث: ${ticket['resolution_note']}', style: Theme.of(context).textTheme.bodySmall),
            ],
            if (canManage)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => _updateTicket(ticket),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('تحديث التذكرة'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TicketMetric extends StatelessWidget {
  const _TicketMetric({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(label, style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _TicketFormDialog extends StatefulWidget {
  const _TicketFormDialog();
  @override
  State<_TicketFormDialog> createState() => _TicketFormDialogState();
}

class _TicketFormDialogState extends State<_TicketFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  String _category = 'general';
  String _priority = 'medium';

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: AlertDialog(
      title: const Text('إنشاء تذكرة دعم'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'عنوان المشكلة أو الطلب'),
                  validator: (value) => value == null || value.trim().isEmpty ? 'اكتب عنوان التذكرة' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(labelText: 'التفاصيل', border: OutlineInputBorder()),
                  validator: (value) => value == null || value.trim().isEmpty ? 'اكتب تفاصيل التذكرة' : null,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'التصنيف'),
                  items: const [
                    DropdownMenuItem(value: 'general', child: Text('عام')),
                    DropdownMenuItem(value: 'bug', child: Text('مشكلة تقنية')),
                    DropdownMenuItem(value: 'feature', child: Text('طلب ميزة')),
                    DropdownMenuItem(value: 'billing', child: Text('الفواتير')),
                    DropdownMenuItem(value: 'technical', child: Text('دعم فني')),
                  ],
                  onChanged: (value) => setState(() => _category = value ?? 'general'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _priority,
                  decoration: const InputDecoration(labelText: 'الأولوية'),
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('منخفضة')),
                    DropdownMenuItem(value: 'medium', child: Text('متوسطة')),
                    DropdownMenuItem(value: 'high', child: Text('عالية')),
                    DropdownMenuItem(value: 'urgent', child: Text('عاجلة')),
                  ],
                  onChanged: (value) => setState(() => _priority = value ?? 'medium'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'description': _description.text.trim(),
              'category': _category,
              'priority': _priority,
            });
          },
          child: const Text('إنشاء التذكرة'),
        ),
      ],
    ),
  );
}
