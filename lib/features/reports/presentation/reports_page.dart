import 'dart:ui';
import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/widgets/codex_page_header.dart';

import '../../clients/presentation/clients_providers.dart';
import '../../crm/presentation/crm_providers.dart';
import '../../tasks/domain/task_item.dart';
import '../../tasks/presentation/tasks_providers.dart';
import '../../attendance/presentation/attendance_cairo_business_date_provider.dart';

class _OperationsSnapshot {
  const _OperationsSnapshot({
    required this.clients,
    required this.tasks,
    required this.activities,
    required this.canViewClients,
    required this.canViewTasks,
    required this.canViewCrm,
    required this.canViewOwnerWeeklyReports,
  });

  final int clients;
  final List<TaskItem> tasks;
  final int activities;
  final bool canViewClients;
  final bool canViewTasks;
  final bool canViewCrm;
  final bool canViewOwnerWeeklyReports;
}

final operationsSnapshotProvider = FutureProvider<_OperationsSnapshot>((ref) async {
  final policyFuture = ref.watch(accessPolicyProvider.future);
  final clientsRepository = ref.watch(clientsRepositoryProvider);
  final tasksRepository = ref.watch(tasksRepositoryProvider);
  final crmRepository = ref.watch(crmRepositoryProvider);
  final policy = await policyFuture;
  final canViewClients = policy.allows(CodexPermission.viewClients);
  // Task managers can read their permitted task scope; RLS still limits
  // non-team managers to tasks assigned to or created by the current user.
  final canViewTasks = policy.allows(CodexPermission.viewTasks) ||
      policy.allows(CodexPermission.manageTasks);
  final canViewCrm = policy.allows(CodexPermission.viewCrm);

  final clients = canViewClients
      ? await clientsRepository.getClients()
      : const [];
  final tasks = canViewTasks
      ? await tasksRepository.getTasks()
      : const <TaskItem>[];
  final activities = canViewCrm
      ? await crmRepository.getActivities()
      : const [];

  return _OperationsSnapshot(
    clients: clients.length,
    tasks: tasks,
    activities: activities.length,
    canViewClients: canViewClients,
    canViewTasks: canViewTasks,
    canViewCrm: canViewCrm,
    canViewOwnerWeeklyReports: policy.allows(CodexPermission.viewOwnerWeeklyReports) &&
        policy.role == CodexRole.owner,
  );
});

class ReportsPage extends ConsumerWidget {
  const ReportsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(operationsSnapshotProvider);
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: Text(codexText(context, 'تقارير الأداء')), actions: [
          IconButton(tooltip: codexText(context, 'تحديث'), onPressed: () => ref.invalidate(operationsSnapshotProvider), icon: const Icon(Icons.refresh)),
        ]),
        body: snapshot.when(
          loading: () => const CodexLoadingSkeleton(),
          error: (_, __) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(codexText(context, 'تعذر تحميل مؤشرات الأداء')),
            TextButton(onPressed: () => ref.invalidate(operationsSnapshotProvider), child: Text(codexText(context, 'إعادة المحاولة'))),
          ])),
          data: (data) {
            // Compare instants in UTC so device-local DateTime settings cannot
            // affect overdue counts. Due-today is a Cairo calendar-day metric:
            // task timestamps are parsed as UTC, then localized to the device's
            // configured Cairo timezone before comparing calendar components.
            final nowUtc = DateTime.now().toUtc();
            final cairoBusinessDate = ref.watch(attendanceCairoBusinessDateProvider).valueOrNull;
            final completed = data.tasks.where((t) => t.status == TaskStatus.done).length;
            final overdue = data.tasks.where((t) =>
                t.status != TaskStatus.done &&
                t.status != TaskStatus.cancelled &&
                t.dueAt?.toUtc().isBefore(nowUtc) == true).length;
            final dueToday = cairoBusinessDate == null
                ? null
                : data.tasks.where((t) {
                    if (t.status == TaskStatus.done ||
                        t.status == TaskStatus.cancelled ||
                        t.dueAt == null) {
                      return false;
                    }
                    final cairoDueAt = t.dueAt!.toLocal();
                    return cairoDueAt.year == cairoBusinessDate.year &&
                        cairoDueAt.month == cairoBusinessDate.month &&
                        cairoDueAt.day == cairoBusinessDate.day;
                  }).length;
            final countableTasks = data.tasks.where((t) => t.status != TaskStatus.cancelled).length;
            final completion = countableTasks == 0 ? 0.0 : completed / countableTasks;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 18, 16, 32), children: [
              const _ReportsHero(),
              const SizedBox(height: 10),
              Text(codexText(context, 'تُعرض المؤشرات التي تسمح بها صلاحيات حسابك فقط.'), style: TextStyle(color: CodexColors.secondary, fontSize: 11)),
              const SizedBox(height: 14),
              LayoutBuilder(builder: (context, box) {
                final columns = box.maxWidth >= 900 ? 3 : box.maxWidth >= 520 ? 2 : 1;
                final itemWidth = (box.maxWidth - (columns - 1) * 10) / columns;
                final metrics = <_Metric>[
                  if (data.canViewClients)
                    _Metric(label: 'العملاء الظاهرون للمستخدم', value: '${data.clients}', icon: Icons.people_outline),
                  if (data.canViewTasks) ...[
                    _Metric(label: 'إجمالي المهام', value: '${data.tasks.length}', icon: Icons.task_alt),
                    _Metric(label: 'مهام مكتملة', value: '$completed', icon: Icons.check_circle_outline),
                    _Metric(label: 'مهام متأخرة', value: '$overdue', icon: Icons.warning_amber_outlined),
                    _Metric(label: 'مهام مستحقة اليوم', value: dueToday?.toString() ?? '—', icon: Icons.today_outlined),
                  ],
                  if (data.canViewCrm)
                    _Metric(label: 'أنشطة CRM', value: '${data.activities}', icon: Icons.forum_outlined),
                ];
                if (metrics.isEmpty) {
                  return Text(codexText(context, 'لا توجد صلاحيات إضافية لعرض مؤشرات العملاء أو المهام أو CRM.'));
                }
                return Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final metric in metrics) SizedBox(width: itemWidth, child: metric),
                ]);
              }),
              const SizedBox(height: 16),
              if (data.canViewTasks) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                codexText(context, 'معدل إنجاز المهام (باستثناء الملغاة)'),
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Text(
                              '${(completion * 100).toStringAsFixed(0)}%',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: CodexColors.primary,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 13),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: LinearProgressIndicator(
                            value: completion,
                            minHeight: 10,
                            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          codexText(context, 'نسبة المهام المكتملة من المهام غير الملغاة ضمن نطاق صلاحياتك.'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _TaskInsightsChart(completed: completed, overdue: overdue, dueToday: dueToday),
                const SizedBox(height: 18),
              ],
              if (data.canViewOwnerWeeklyReports) const OwnerWeeklyReportsPanel(),
            ]);
          },
        ),
      ),
    );
  }
}


class _TaskInsightsChart extends StatelessWidget {
  const _TaskInsightsChart({required this.completed, required this.overdue, required this.dueToday});
  final int completed, overdue, dueToday;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final values = <({String label, int value, Color color, IconData icon})>[
      (label: codexText(context, 'مكتملة'), value: completed, color: colors.tertiary, icon: Icons.check_circle_outline_rounded),
      (label: codexText(context, 'متأخرة'), value: overdue, color: colors.error, icon: Icons.warning_amber_rounded),
      (label: codexText(context, 'مستحقة اليوم'), value: dueToday, color: colors.primary, icon: Icons.today_rounded),
    ];
    final maximum = values.fold<int>(1, (current, item) => item.value > current ? item.value : current);
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: colors.outlineVariant.withOpacity(.7))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'نظرة سريعة على حالة المهام'), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(codexText(context, 'مقارنة مباشرة للأعداد الحالية ضمن صلاحياتك.'), style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          const SizedBox(height: 18),
          SizedBox(height: 142, child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final item in values)
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text('${item.value}', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(height: 7),
                AnimatedContainer(duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 420), curve: Curves.easeOutCubic, height: 76 * item.value / maximum + 4, decoration: BoxDecoration(color: item.color.withOpacity(.88), borderRadius: const BorderRadius.vertical(top: Radius.circular(9)))),
                const SizedBox(height: 8),
                Icon(item.icon, size: 15, color: item.color),
                const SizedBox(height: 3),
                Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
              ]))),
          ])),
        ]),
      ),
    );
  }
}



class _ReportsHero extends StatelessWidget {
  const _ReportsHero();

  @override
  Widget build(BuildContext context) => CodexPageHeader(
        icon: Icons.insights_rounded,
        title: codexText(context, 'مركز التقارير والتحليلات'),
        subtitle: codexText(context, 'رؤية أوضح لأداء الأعمال والتشغيل واتخاذ القرار.'),
      );
}
class OwnerWeeklyReportsPanel extends ConsumerStatefulWidget {
  const OwnerWeeklyReportsPanel({super.key});

  @override
  ConsumerState<OwnerWeeklyReportsPanel> createState() => _OwnerWeeklyReportsPanelState();
}

class _OwnerWeeklyReportsPanelState extends ConsumerState<OwnerWeeklyReportsPanel> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('تعذر الاتصال بالخدمة');
    final rows = await client
        .from('weekly_owner_reports')
        .select('id,period_start,period_end,pdf_status,pdf_storage_path,generated_at')
        .order('generated_at', ascending: false)
        .limit(12);
    final reports = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    if (reports.isEmpty) return reports;
    final reportIds = reports.map((row) => row['id'] as String).toList();
    final fileRows = await client
        .from('weekly_owner_report_files')
        .select('id,report_id,employee_uid,file_type,storage_path,pdf_status')
        .inFilter('report_id', reportIds);
    final versionRows = await client
        .from('weekly_owner_report_file_versions')
        .select('id,report_id,employee_uid,file_type,storage_path,pdf_status,generated_at,archived_at')
        .inFilter('report_id', reportIds)
        .order('archived_at', ascending: false);
    final allFileRows = <dynamic>[...fileRows, ...versionRows];
    final employeeIds = allFileRows
        .where((row) => row['employee_uid'] != null)
        .map((row) => row['employee_uid'] as String)
        .toSet()
        .toList();
    final userRows = employeeIds.isEmpty
        ? <Map<String, dynamic>>[]
        : (await client.from('app_users').select('firebase_uid,full_name,job_title')
            .inFilter('firebase_uid', employeeIds))
            .map((row) => Map<String, dynamic>.from(row)).toList();
    final names = {
      for (final user in userRows)
        user['firebase_uid'] as String: user['full_name'] as String? ?? 'موظف',
    };
    final grouped = <String, List<Map<String, dynamic>>>{};
    final groupedVersions = <String, List<Map<String, dynamic>>>{};
    for (final row in fileRows) {
      final file = Map<String, dynamic>.from(row);
      final uid = file['employee_uid'] as String?;
      file['employee_name'] = uid == null ? 'ملخص الفريق' : names[uid] ?? 'موظف';
      grouped.putIfAbsent(file['report_id'] as String, () => []).add(file);
    }
    for (final row in versionRows) {
      final file = Map<String, dynamic>.from(row);
      final uid = file['employee_uid'] as String?;
      file['employee_name'] = uid == null ? 'ملخص الفريق' : names[uid] ?? 'موظف';
      groupedVersions.putIfAbsent(file['report_id'] as String, () => []).add(file);
    }
    return reports.map((report) => {
      ...report,
      'files': grouped[report['id']] ?? <Map<String, dynamic>>[],
      'file_versions': groupedVersions[report['id']] ?? <Map<String, dynamic>>[],
    }).toList();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<void> _downloadPath(String path) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null || path.isEmpty) return;
    try {
      final signedUrl = await client.storage
          .from('owner-weekly-reports')
          .createSignedUrl(path, 3600);
      if (!mounted) return;
      final uri = Uri.tryParse(signedUrl);
      if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('تعذر فتح رابط التقرير');
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر تنزيل التقرير. تحقق من الاتصال والصلاحيات وحاول مرة أخرى.'))),
        );
      }
    }
  }

  Future<void> _generate(Map<String, dynamic> report) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final response = await client.functions.invoke(
        'generate-owner-weekly-pdf',
        body: {'report_id': report['id']},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError('خدمة PDF أعادت الحالة ${response.status}');
      }
      if (mounted) {
        _refresh();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تم إنشاء ملف PDF بنجاح.'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر إنشاء التقرير. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'التقارير الأسبوعية للـOwner',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ),
                IconButton(
                  onPressed: _refresh,
                  tooltip: codexText(context, 'تحديث التقارير'),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const Text(
              'تقارير تشغيلية سرية تظهر لحسابات Owner النشطة فقط.',
              style: TextStyle(fontSize: 11, color: CodexColors.secondary),
            ),
            const SizedBox(height: 10),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Text(codexText(context, 'تعذر تحميل تقارير المالك الآن. حاول مرة أخرى.'));
                }
                final reports = snapshot.data ?? [];
                if (reports.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(codexText(context, 'لم يُنشأ تقرير أسبوعي بعد. موعد الإنشاء التلقائي كل يوم جمعة صباحًا بعد اكتمال أسبوع العمل.')),
                  );
                }
                return Column(
                  children: [
                    for (final report in reports)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            border: Border.all(color: Theme.of(context).dividerColor),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                              const Icon(Icons.picture_as_pdf_outlined, size: 26),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${report['period_start']} — ${report['period_end']}',
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      report['pdf_status'] == 'generated'
                                          ? 'ملف PDF جاهز'
                                          : report['pdf_status'] == 'failed'
                                              ? 'فشل إنشاء PDF'
                                              : 'بانتظار إنشاء PDF',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                                  if (report['pdf_status'] != 'generated')
                                    IconButton(
                                      tooltip: codexText(context, 'إنشاء ملفات PDF'),
                                      onPressed: () => _generate(report),
                                      icon: const Icon(Icons.picture_as_pdf_rounded),
                                    ),
                                ],
                              ),
                              const Divider(height: 18),
                          for (final fileItem in (report['files'] as List? ?? const []))
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(fileItem['file_type'] == 'aggregate'
                                  ? Icons.summarize_outlined
                                  : Icons.person_outline_rounded),
                              title: Text(fileItem['file_type'] == 'aggregate'
                                  ? 'التقرير التجميعي للفريق'
                                  : 'تقرير الموظف: ${fileItem['employee_name']}'),
                              subtitle: Text(fileItem['pdf_status'] == 'generated' ? codexText(context, 'PDF جاهز') : codexText(context, 'غير جاهز')),
                              trailing: IconButton(
                                tooltip: codexText(context, 'تنزيل PDF'),
                                onPressed: fileItem['pdf_status'] == 'generated'
                                    ? () => _downloadPath(fileItem['storage_path'] as String)
                                    : null,
                                icon: const Icon(Icons.download_rounded),
                              ),
                              ),
                          final archivedFiles = report['file_versions'] as List? ?? const [];
                          if (archivedFiles.isNotEmpty) ...[
                            const Divider(height: 18),
                            Text(
                              codexText(context, 'النسخ السابقة المحفوظة'),
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900),
                            ),
                            for (final fileItem in archivedFiles)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.history_rounded),
                                title: Text(fileItem['file_type'] == 'aggregate'
                                    ? codexText(context, 'نسخة سابقة • تقرير الفريق')
                                    : codexText(context, 'نسخة سابقة • ${fileItem['employee_name']}')),
                                subtitle: Text('${codexText(context, 'تاريخ الإنشاء')}: ${fileItem['generated_at']}'),
                                trailing: IconButton(
                                  tooltip: codexText(context, 'تنزيل النسخة المحفوظة'),
                                  onPressed: fileItem['pdf_status'] == 'generated'
                                      ? () => _downloadPath(fileItem['storage_path'] as String)
                                      : null,
                                  icon: const Icon(Icons.download_rounded),
                                ),
                              ),
                          ],
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class EmployeeTargetsPanel extends ConsumerStatefulWidget {
  const EmployeeTargetsPanel({super.key});
  @override
  ConsumerState<EmployeeTargetsPanel> createState() => _EmployeeTargetsPanelState();
}
class _EmployeeTargetsPanelState extends ConsumerState<EmployeeTargetsPanel> {
  Future<List<Map<String, dynamic>>>? _future;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }
  Future<List<Map<String, dynamic>>> _load() async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) throw StateError('تعذر الاتصال بالخدمة');
    const pageSize = 500;
    final rows = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await client.from('employee_targets')
          .select('id,employee_uid,metric_label,period_type,period_start,period_end,target_value,actual_value,unit')
          .order('period_start', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) break;
      offset += page.length;
    }
    final contacts = await client.rpc('get_chat_contacts') as List;
    final names = <String,String>{};
    for (final item in contacts) {
      final row = Map<String,dynamic>.from(item as Map);
      names[row['firebase_uid'] as String] = (row['full_name'] as String?) ?? (row['username'] as String?) ?? 'موظف';
    }
    return rows.map((row) => <String,dynamic>{...Map<String,dynamic>.from(row), 'employee_name': names[row['employee_uid']] ?? 'موظف'}).toList();
  }
  Future<void> _addTarget() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    if (!policy.allows(CodexPermission.viewTargets) ||
        !policy.allows(CodexPermission.manageTargets)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(codexText(context, 'لا تملك صلاحية إدارة الأهداف.')),
      ));
      return;
    }
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      final contacts = await client.rpc('get_chat_contacts') as List;
      final employees = contacts.map((e) => Map<String,dynamic>.from(e as Map)).where((e) => e['role'] == 'member').toList();
      if (!mounted) return;
      if (employees.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'لا يوجد حساب Member نشط. أضف حساب الموظف أولًا من إدارة المستخدمين.'))));
        return;
      }
      final data = await showDialog<Map<String,dynamic>>(
        context: context,
        builder: (_) => _TargetDialog(employees: employees, businessDate: businessDate),
      );
      if (data == null || !mounted) return;
      final uid = client.auth.currentUser?.id;
      if (uid == null) throw StateError('Your session has expired.');
      await client.from('employee_targets').insert({
        ...data,
        'created_by_uid': uid,
      }).select('id').single();
      if (mounted) setState(() => _future = _load());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر حفظ الهدف. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _addTemplate() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return;
    if (!policy.allows(CodexPermission.viewTargets) ||
        !policy.allows(CodexPermission.manageTargets)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(codexText(context, 'لا تملك صلاحية إدارة الأهداف.')),
      ));
      return;
    }
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final businessDate = await ref.read(attendanceCairoBusinessDateProvider.future);
      final weekStart = DateTime(businessDate.year, businessDate.month, businessDate.day)
          .subtract(Duration(days: (businessDate.weekday + 1) % 7));
      final weekEnd = weekStart.add(const Duration(days: 6));
      final contacts = await client.rpc('get_chat_contacts') as List;
      final employees = contacts.map((e) => Map<String,dynamic>.from(e as Map)).where((e) => e['role'] == 'member').toList();
      if (!mounted) return;
      if (employees.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'لا يوجد حساب Member نشط. أضف حساب الموظف أولًا من إدارة المستخدمين.'))));
        return;
      }
      final data = await showDialog<Map<String,dynamic>>(
        context: context,
        builder: (_) => _TargetTemplateDialog(employees: employees, periodStart: weekStart, periodEnd: weekEnd),
      );
      if (data == null || !mounted) return;
      final count = await client.rpc('create_employee_target_template', params: {
        'p_employee_uid': data['employee_uid'],
        'p_template_key': data['template_key'],
        'p_period_start': data['period_start'],
        'p_period_end': data['period_end'],
      });
      if (mounted) {
        setState(() => _future = _load());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(count == 0 ? codexText(context, 'الأهداف موجودة بالفعل لهذا الموظف وهذا الأسبوع.') : '${codexText(context, 'تم إنشاء')} $count ${codexText(context, 'هدفًا أسبوعيًا')}')),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إنشاء مجموعة الأهداف. راجع البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = (policy?.allows(CodexPermission.viewTargets) ?? false) &&
        (policy?.allows(CodexPermission.manageTargets) ?? false);
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(codexText(context, 'الأهداف الأسبوعية والشهرية'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
        if (canManage) IconButton(onPressed: _addTemplate, icon: const Icon(Icons.playlist_add_check_circle_outlined), tooltip: codexText(context, 'إنشاء أهداف حسب الدور')),
        if (canManage) IconButton(onPressed: _addTarget, icon: const Icon(Icons.add_circle_outline), tooltip: codexText(context, 'إضافة هدف منفرد')),
        IconButton(onPressed: () => setState(() => _future = _load()), icon: const Icon(Icons.refresh), tooltip: codexText(context, 'تحديث')),
      ]),
      const SizedBox(height: 8),
      FutureBuilder<List<Map<String,dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator()));
          if (snapshot.hasError) return Text(codexText(context, 'تعذر تحميل الأهداف الآن. حاول مرة أخرى.'));
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return Text(codexText(context, 'لم يتم تحديد أهداف للفريق بعد.'));
          return Column(children: rows.map((row) {
            final target = (row['target_value'] as num?)?.toDouble() ?? 0;
            final actual = (row['actual_value'] as num?)?.toDouble() ?? 0;
            final ratio = target <= 0 ? 0.0 : (actual / target).clamp(0.0, 1.0).toDouble();
            final period = row['period_type'] == 'weekly' ? 'أسبوعي' : 'شهري';
            return Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${row['metric_label']} • ${row['employee_name']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                Text(period, style: Theme.of(context).textTheme.bodySmall),

              ]),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: ratio, minHeight: 7, borderRadius: BorderRadius.circular(8)),
              const SizedBox(height: 4),
              Text('${actual.toStringAsFixed(0)} / ${target.toStringAsFixed(0)} ${row['unit']}', style: Theme.of(context).textTheme.bodySmall),
            ]));
          }).toList());
        },
      ),
    ])));
  }
}

class _TargetTemplateDialog extends StatefulWidget {
  const _TargetTemplateDialog({required this.employees, required this.periodStart, required this.periodEnd});
  final List<Map<String,dynamic>> employees;
  final DateTime periodStart;
  final DateTime periodEnd;
  @override
  State<_TargetTemplateDialog> createState() => _TargetTemplateDialogState();
}
class _TargetTemplateDialogState extends State<_TargetTemplateDialog> {
  String? _employee;
  String _template = 'marketing';
  @override
  void initState() {
    super.initState();
    _employee = widget.employees.first['firebase_uid'] as String?;
  }
  String _employeeName(Map<String,dynamic> e) =>
      (e['full_name'] as String?) ?? (e['username'] as String?) ?? 'موظف';
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'إنشاء مجموعة أهداف أسبوعية')),
      content: SizedBox(width: MediaQuery.sizeOf(context).width < 520 ? MediaQuery.sizeOf(context).width * .78 : 440, child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(
          initialValue: _employee,
          decoration: InputDecoration(labelText: codexText(context, 'الموظف')),
          items: widget.employees.map((e) => DropdownMenuItem(
            value: e['firebase_uid'] as String,
            child: Text(_employeeName(e)),
          )).toList(),
          onChanged: (v) => setState(() => _employee = v),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: _template,
          decoration: InputDecoration(labelText: codexText(context, 'قالب الدور')),
          items: const [
            DropdownMenuItem(value: 'marketing', child: Text('Marketing')),
            DropdownMenuItem(value: 'sales', child: Text('Sales')),
            DropdownMenuItem(value: 'page_manager', child: Text('Page Manager')),
          ],
          onChanged: (v) => setState(() => _template = v ?? 'marketing'),
        ),
        const SizedBox(height: 12),
        Text('${codexText(context, 'الفترة')}: ${widget.periodStart.day}/${widget.periodStart.month} – ${widget.periodEnd.day}/${widget.periodEnd.month}'),
        const SizedBox(height: 4),
        Text(codexText(context, 'سيتم تجاهل المؤشرات الموجودة بالفعل لهذا الموظف ولن يتم تصفير إنجازاتها.'), style: TextStyle(fontSize: 11)),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: _employee == null ? null : () => Navigator.pop(context, {
            'employee_uid': _employee,
            'template_key': _template,
            'period_start': widget.periodStart.toIso8601String().substring(0,10),
            'period_end': widget.periodEnd.toIso8601String().substring(0,10),
          }),
          child: Text(codexText(context, 'إنشاء الأهداف')),
        ),
      ],
    ),
  );
}

class _TargetDialog extends StatefulWidget {
  const _TargetDialog({required this.employees, required this.businessDate});
  final List<Map<String,dynamic>> employees;
  final DateTime businessDate;
  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}
class _TargetDialogState extends State<_TargetDialog> {
  final _label = TextEditingController();
  final _value = TextEditingController();
  String _period = 'weekly';
  String? _employee;
  @override
  void dispose() { _label.dispose(); _value.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: Directionality.of(context), child: AlertDialog(
    title: Text(codexText(context, 'تحديد هدف للموظف')),
    content: SizedBox(width: MediaQuery.sizeOf(context).width < 500 ? MediaQuery.sizeOf(context).width * .78 : 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _label, decoration: InputDecoration(labelText: codexText(context, 'اسم المؤشر (مثل عدد العملاء الجدد)'))),
      const SizedBox(height: 10),
      TextField(controller: _value, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: codexText(context, 'القيمة المستهدفة'))),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(initialValue: _period, decoration: InputDecoration(labelText: codexText(context, 'الفترة')), items: [
        DropdownMenuItem(value: 'weekly', child: Text(codexText(context, 'أسبوعي'))),
        DropdownMenuItem(value: 'monthly', child: Text(codexText(context, 'شهري'))),
      ], onChanged: (v) => setState(() => _period = v ?? 'weekly')),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(initialValue: _employee, decoration: InputDecoration(labelText: codexText(context, 'الموظف')), items: widget.employees.map((e) => DropdownMenuItem(value: e['firebase_uid'] as String, child: Text((e['full_name'] as String?) ?? (e['username'] as String?) ?? 'موظف'))).toList(), onChanged: (v) => setState(() => _employee = v)),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
      FilledButton(onPressed: () {
        final value = double.tryParse(_value.text.trim());
        if (_label.text.trim().isEmpty || value == null || value <= 0 || _employee == null) return;
        final now = widget.businessDate;
        final start = _period == 'weekly' ? DateTime(now.year, now.month, now.day - ((now.weekday + 1) % 7)) : DateTime(now.year, now.month, 1);
        final end = _period == 'weekly' ? start.add(const Duration(days: 6)) : DateTime(now.year, now.month + 1, 0);
        Navigator.pop(context, {
          'employee_uid': _employee, 'metric_key': _label.text.trim().toLowerCase().replaceAll(' ', '_'),
          'metric_label': _label.text.trim(), 'period_type': _period,
          'period_start': start.toIso8601String().substring(0,10), 'period_end': end.toIso8601String().substring(0,10),
          'target_value': value, 'unit': 'count',
        });
      }, child: Text(codexText(context, 'حفظ الهدف'))),
    ],
  ));
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(.72)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [scheme.primary.withOpacity(.16), scheme.secondary.withOpacity(.06)],
              ),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: scheme.primary.withOpacity(.12)),
            ),
            child: Icon(icon, color: scheme.primary, size: 20),
          ),
          const SizedBox(height: 13),
          Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: 4),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(height: 1.4, color: scheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}
