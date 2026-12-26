import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class SalesActivityPage extends ConsumerStatefulWidget {
  const SalesActivityPage({required this.opportunityId, super.key});
  final String opportunityId;

  @override
  ConsumerState<SalesActivityPage> createState() => _SalesActivityPageState();
}

class _SalesActivityPageState extends ConsumerState<SalesActivityPage> {
  late Future<_SalesActivityData> _future;
  _SalesActivityData? _cachedData;
  bool _refreshing = false;
  bool _refreshRequested = false;

  static const _stages = {
    'lead': 'عميل محتمل', 'qualified': 'مؤهل', 'proposal': 'عرض سعر',
    'negotiation': 'تفاوض', 'won': 'تم البيع', 'lost': 'خسارة',
  };

  static const _types = {
    'call': 'مكالمة',
    'whatsapp': 'واتساب',
    'email': 'بريد إلكتروني',
    'meeting': 'اجتماع',
    'note': 'ملاحظة',
    'follow_up': 'متابعة',
  };

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_SalesActivityData> _load() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (policy?.allows(CodexPermission.viewSales) != true &&
        policy?.allows(CodexPermission.manageSales) != true &&
        policy?.allows(CodexPermission.createOwnSales) != true) {
      throw StateError('لا تملك صلاحية عرض سجل المبيعات.');
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة');
    final opportunity = await db
        .from('sales_opportunities')
        .select('id,title,client_id,stage,owner_uid,created_by_uid')
        .eq('id', widget.opportunityId)
        .single();
    const pageSize = 500;
    final activities = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      final rows = await db
          .from('sales_activities')
          .select('id,opportunity_id,client_id,performed_by_uid,activity_type,title,description,outcome,follow_up_at,follow_up_status,occurred_at,created_at')
          .eq('opportunity_id', widget.opportunityId)
          .order('occurred_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + pageSize - 1);
      final page = rows.map((e) => Map<String, dynamic>.from(e)).toList();
      activities.addAll(page);
      if (page.length < pageSize) break;
      offset += page.length;
    }
    return _SalesActivityData(
      Map<String, dynamic>.from(opportunity),
      activities,
    );
  }

  void _refresh() {
    if (_refreshing) {
      _refreshRequested = true;
      return;
    }
    setState(() {
      _refreshing = true;
      _future = _load();
    });
    _future.then(
      (data) {
        if (mounted) setState(() => _cachedData = data);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (mounted) _message('تعذر تحديث سجل المتابعة. البيانات المعروضة لم يتم مسحها.');
      },
    ).whenComplete(() {
      if (mounted) {
        final refreshAgain = _refreshRequested;
        _refreshRequested = false;
        setState(() => _refreshing = false);
        if (refreshAgain) _refresh();
      }
    });
  }

  Future<void> _add(Map<String, dynamic> opportunity) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final currentUid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canManage = policy?.allows(CodexPermission.manageSales) ?? false;
    final isOpportunityMember = opportunity['owner_uid']?.toString() == currentUid ||
        opportunity['created_by_uid']?.toString() == currentUid;
    final canAccessSales = policy?.allows(CodexPermission.viewSales) == true ||
        policy?.allows(CodexPermission.manageSales) == true ||
        policy?.allows(CodexPermission.createOwnSales) == true;
    if (!canAccessSales || (!canManage && !isOpportunityMember)) {
      _message('تسجيل نشاط يتطلب صلاحية إدارة المبيعات أو أن تكون مسؤولًا عن الفرصة.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _SalesActivityDialog(),
    );
    if (values == null || !mounted) return;
    try {
      await db.from('sales_activities').insert({
        ...values,
        'opportunity_id': opportunity['id'],
        'client_id': opportunity['client_id'],
        'performed_by_uid': uid,
      });
      _refresh();
      if (mounted) _message('تم تسجيل النشاط في سجل الفرصة.');
    } catch (e) {
      if (mounted) _message('تعذر تسجيل النشاط. تحقق من البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _complete(
    Map<String, dynamic> activity,
    Map<String, dynamic> opportunity,
  ) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    final canManage = policy?.allows(CodexPermission.manageSales) ?? false;
    final isOpportunityMember = opportunity['owner_uid']?.toString() == uid ||
        opportunity['created_by_uid']?.toString() == uid;
    final isPerformer = activity['performed_by_uid']?.toString() == uid;
    final canAccessSales = policy?.allows(CodexPermission.viewSales) == true ||
        policy?.allows(CodexPermission.manageSales) == true ||
        policy?.allows(CodexPermission.createOwnSales) == true;
    if (!canAccessSales || (!canManage && (!isPerformer || !isOpportunityMember))) {
      _message('إكمال المتابعة متاح لمنفّذ النشاط أو مدير المبيعات ضمن صلاحيات الفرصة.');
      return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final updated = await db.from('sales_activities').update({
        'follow_up_status': 'completed',
      }).eq('id', activity['id']).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('لم يتم تحديث المتابعة؛ قد لا تملك الصلاحية أو أن السجل لم يعد موجودًا.');
      }
      _refresh();
    } catch (e) {
      if (mounted) _message('تعذر إكمال المتابعة. ربما تغيرت الحالة أو لا تملك الصلاحية.');
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canView = policy?.allows(CodexPermission.viewSales) == true ||
        policy?.allows(CodexPermission.manageSales) == true ||
        policy?.allows(CodexPermission.createOwnSales) == true;
    final canManageSales = policy?.allows(CodexPermission.manageSales) ?? false;
    final uid = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'سجل متابعة فرصة البيع')),
          actions: [IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh))],
        ),
        body: FutureBuilder<_SalesActivityData>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasData) _cachedData = snap.data;
            if (snap.connectionState == ConnectionState.waiting &&
                snap.data == null && _cachedData == null) {
              return const CodexLoadingSkeleton();
            }
            if (snap.hasError && _cachedData == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.timeline_outlined, size: 42),
                    Text(codexText(context, 'تعذر تحميل سجل المتابعة')),
                    Text(codexText(context, 'تعذر تحميل الأنشطة الآن. حاول مرة أخرى.'), textAlign: TextAlign.center),
                    TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
                  ]),
                ),
              );
            }
            final data = snap.data ?? _cachedData!;
            final pending = data.activities.where((e) => e['follow_up_status'] == 'pending').length;
            final isOpportunityMember = data.opportunity['owner_uid']?.toString() == uid ||
                data.opportunity['created_by_uid']?.toString() == uid;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_refreshing) const LinearProgressIndicator(minHeight: 2),
                _SalesActivityHero(
                  opportunityTitle: data.opportunity['title'] as String? ?? 'فرصة بيع',
                  stage: codexText(context, _stages[data.opportunity['stage']] ?? 'غير محدد'),
                  activityCount: data.activities.length,
                  pendingCount: pending,
                ),
                const SizedBox(height: 16),
                const SizedBox(height: 12),
                if (data.activities.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: Text(codexText(context, 'لا يوجد سجل متابعة لهذه الفرصة حتى الآن.'))),
                  ),
                for (final activity in data.activities)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.history),
                          const SizedBox(width: 8),
                          Expanded(child: Text(activity['title'] as String? ?? codexText(context, 'نشاط'),
                              style: const TextStyle(fontWeight: FontWeight.w900))),
                          Chip(label: Text(codexText(context, _types[activity['activity_type']] ?? 'نشاط'))),
                        ]),
                        if ((activity['description'] as String? ?? '').trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(activity['description'] as String),
                          ),
                        if ((activity['outcome'] as String? ?? '').trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('${codexText(context, 'النتيجة')}: ${activity['outcome']}'),
                          ),
                        const SizedBox(height: 8),
                        Text('${codexText(context, 'التاريخ')}: ${activity['occurred_at']}',
                            style: Theme.of(context).textTheme.bodySmall),
                        if (activity['follow_up_at'] != null)
                          Text('${codexText(context, 'موعد المتابعة')}: ${activity['follow_up_at']}',
                              style: Theme.of(context).textTheme.bodySmall),
                        if (activity['follow_up_status'] == 'pending' &&
                            canView &&
                            (canManageSales ||
                                (activity['performed_by_uid']?.toString() == uid && isOpportunityMember)))
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton.icon(
                              onPressed: () => _complete(activity, data.opportunity),
                              icon: const Icon(Icons.check_circle_outline),
                              label: Text(codexText(context, 'إكمال المتابعة')),
                            ),
                          ),
                      ]),
                    ),
                  ),
              ],
            );
          },
        ),
        floatingActionButton: canView
            ? FutureBuilder<_SalesActivityData>(
                future: _future,
                builder: (context, snapshot) {
                  final opportunity = snapshot.data?.opportunity ?? _cachedData?.opportunity;
                  final canAdd = opportunity != null &&
                      (canManageSales || opportunity['owner_uid']?.toString() == uid ||
                          opportunity['created_by_uid']?.toString() == uid);
                  if (!canAdd) return const SizedBox.shrink();
                  return FloatingActionButton.extended(
                onPressed: () async {
                  final data = _cachedData;
                  if (data != null) {
                    _add(data.opportunity);
                    return;
                  }
                  try {
                    final loaded = await _future;
                    if (mounted) _add(loaded.opportunity);
                  } catch (_) {
                    if (mounted) _message(codexText(context, 'تعذر تحميل سجل المتابعة. حدّث الصفحة وحاول مرة أخرى.'));
                  }
                },
                icon: const Icon(Icons.add),
                label: Text(codexText(context, 'تسجيل نشاط')),
              );
                },
              )
            : null,
      ),
    );
  }
}


class _SalesActivityHero extends StatelessWidget {
  const _SalesActivityHero({
    required this.opportunityTitle,
    required this.stage,
    required this.activityCount,
    required this.pendingCount,
  });

  final String opportunityTitle;
  final String stage;
  final int activityCount;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF2563EB), Color(0xFF172554), Color(0xFF080A0F)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                ),
                child: const Icon(Icons.timeline_rounded, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'CODEX SALES INTELLIGENCE',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              const Icon(Icons.auto_graph_rounded, color: Color(0xFFBFDBFE)),
            ],
          ),
          const SizedBox(height: 20),
          Text(codexText(context, 'سجل متابعة فرصة البيع'),
            style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 7),
          Text(
            opportunityTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 14),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SalesHeroMetric(label: codexText(context, 'الأنشطة المسجلة'), value: '$activityCount'),
              _SalesHeroMetric(label: codexText(context, 'متابعات معلقة'), value: '$pendingCount'),
              _SalesHeroMetric(label: codexText(context, 'مرحلة الفرصة'), value: stage),
            ],
          ),
        ],
      ),
    );
  }
}

class _SalesHeroMetric extends StatelessWidget {
  const _SalesHeroMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 104, maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11)),
          const SizedBox(height: 3),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
        ],
      ),
    );
  }
}

class _SalesActivityData {
  const _SalesActivityData(this.opportunity, this.activities);
  final Map<String, dynamic> opportunity;
  final List<Map<String, dynamic>> activities;
}

class _SalesActivityDialog extends StatefulWidget {
  const _SalesActivityDialog();

  @override
  State<_SalesActivityDialog> createState() => _SalesActivityDialogState();
}

class _SalesActivityDialogState extends State<_SalesActivityDialog> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _outcome = TextEditingController();
  String _type = 'call';
  bool _needsFollowUp = false;
  DateTime _followUp = DateTime.now().add(const Duration(days: 1));

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _outcome.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: Directionality.of(context),
        child: AlertDialog(
          title: Text(codexText(context, 'تسجيل نشاط مبيعات')),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DropdownButtonFormField<String>(
                  value: _type,
                  decoration: InputDecoration(labelText: codexText(context, 'نوع النشاط')),
                  items: _SalesActivityPageState._types.entries
                      .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) => setState(() => _type = v ?? _type),
                ),
                const SizedBox(height: 10),
                TextField(controller: _title, decoration: InputDecoration(labelText: codexText(context, 'عنوان النشاط *'))),
                const SizedBox(height: 10),
                TextField(controller: _description, maxLines: 3,
                    decoration: InputDecoration(labelText: codexText(context, 'التفاصيل'))),
                const SizedBox(height: 10),
                TextField(controller: _outcome, maxLines: 2,
                    decoration: InputDecoration(labelText: codexText(context, 'النتيجة'))),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _needsFollowUp,
                  onChanged: (v) => setState(() => _needsFollowUp = v),
                  title: Text(codexText(context, 'تحديد متابعة لاحقة')),
                ),
                if (_needsFollowUp)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(codexText(context, 'موعد المتابعة')),
                    subtitle: Text(_followUp.toLocal().toString().substring(0, 16)),
                    trailing: const Icon(Icons.calendar_month_outlined),
                    onTap: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _followUp,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (date != null && mounted) {
                        setState(() => _followUp = DateTime(date.year, date.month, date.day, 10));
                      }
                    },
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(
              onPressed: () {
                final title = _title.text.trim();
                if (title.length < 2) return;
                Navigator.pop(context, {
                  'activity_type': _type,
                  'title': title,
                  'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
                  'outcome': _outcome.text.trim().isEmpty ? null : _outcome.text.trim(),
                  'follow_up_at': _needsFollowUp ? _followUp.toUtc().toIso8601String() : null,
                  'follow_up_status': _needsFollowUp ? 'pending' : 'none',
                  'occurred_at': DateTime.now().toUtc().toIso8601String(),
                });
              },
              child: Text(codexText(context, 'حفظ النشاط')),
            ),
          ],
        ),
      );
}
