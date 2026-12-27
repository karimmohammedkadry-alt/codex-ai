import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';

enum _CalendarKind { task, project, social }

class _CalendarEvent {
  const _CalendarEvent({
    required this.id,
    required this.title,
    required this.date,
    required this.kind,
    this.status = '',
    this.subtitle = '',
  });
  final String id;
  final String title;
  final DateTime date;
  final _CalendarKind kind;
  final String status;
  final String subtitle;
}

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});
  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  late Future<List<_CalendarEvent>> _future;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = DateUtils.dateOnly(DateTime.now());
  bool _weekView = false;
  final Set<_CalendarKind> _visibleKinds = _CalendarKind.values.toSet();

  @override
  void initState() {
    super.initState();
    _future = _loadEvents();
  }

  Future<List<_CalendarEvent>> _loadEvents() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة.');
    final policy = await ref.read(accessPolicyProvider.future);
    final events = <_CalendarEvent>[];

    Future<void> loadTasks() async {
      const pageSize = 500;
      final rows = <dynamic>[];
      var offset = 0;
      while (true) {
        final page = await db.from('tasks')
            .select('id,title,status,start_at,due_at,project_id')
            .order('due_at', ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        rows.addAll(page);
        if (page.length < pageSize) break;
        offset += page.length;
      }
      for (final row in rows) {
        final title = row['title']?.toString().trim() ?? '';
        final due = DateTime.tryParse(row['due_at']?.toString() ?? '');
        if (due != null) {
          events.add(_CalendarEvent(
            id: row['id']?.toString() ?? '',
            title: title.isEmpty ? 'مهمة بدون عنوان' : title,
            date: due.toLocal(),
            kind: _CalendarKind.task,
            status: row['status']?.toString() ?? '',
            subtitle: row['project_id'] == null ? 'مهمة' : 'مهمة مرتبطة بمشروع',
          ));
        }
        final start = DateTime.tryParse(row['start_at']?.toString() ?? '');
        if (start != null && (due == null || !DateUtils.isSameDay(start, due))) {
          events.add(_CalendarEvent(
            id: row['id']?.toString() ?? '',
            title: 'بداية: ${title.isEmpty ? 'مهمة' : title}',
            date: start.toLocal(),
            kind: _CalendarKind.task,
            status: row['status']?.toString() ?? '',
            subtitle: 'بداية المهمة',
          ));
        }
      }
    }

    Future<void> loadProjects() async {
      const pageSize = 500;
      final rows = <dynamic>[];
      var offset = 0;
      while (true) {
        final page = await db.from('projects')
            .select('id,name,status,start_date,due_date')
            .order('due_date', ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        rows.addAll(page);
        if (page.length < pageSize) break;
        offset += page.length;
      }
      for (final row in rows) {
        final title = row['name']?.toString().trim() ?? 'مشروع';
        final due = DateTime.tryParse(row['due_date']?.toString() ?? '');
        if (due != null) {
          events.add(_CalendarEvent(
            id: row['id']?.toString() ?? '',
            title: title,
            date: due.toLocal(),
            kind: _CalendarKind.project,
            status: row['status']?.toString() ?? '',
            subtitle: 'موعد تسليم المشروع',
          ));
        }
        final start = DateTime.tryParse(row['start_date']?.toString() ?? '');
        if (start != null && (due == null || !DateUtils.isSameDay(start, due))) {
          events.add(_CalendarEvent(
            id: row['id']?.toString() ?? '',
            title: title,
            date: start.toLocal(),
            kind: _CalendarKind.project,
            status: row['status']?.toString() ?? '',
            subtitle: 'بداية المشروع',
          ));
        }
      }
    }

    Future<void> loadSocial() async {
      const pageSize = 500;
      final rows = <dynamic>[];
      var offset = 0;
      while (true) {
        final page = await db.from('social_posts')
            .select('id,title,status,scheduled_at,platform')
            .not('scheduled_at', 'is', null)
            .order('scheduled_at', ascending: true)
            .order('id', ascending: true)
            .range(offset, offset + pageSize - 1);
        rows.addAll(page);
        if (page.length < pageSize) break;
        offset += page.length;
      }
      for (final row in rows) {
        final date = DateTime.tryParse(row['scheduled_at']?.toString() ?? '');
        if (date == null) continue;
        final platform = row['platform']?.toString() ?? '';
        events.add(_CalendarEvent(
          id: row['id']?.toString() ?? '',
          title: row['title']?.toString().trim().isNotEmpty == true
              ? row['title'].toString()
              : 'محتوى اجتماعي',
          date: date.toLocal(),
          kind: _CalendarKind.social,
          status: row['status']?.toString() ?? '',
          subtitle: platform.isEmpty ? 'خطة المحتوى' : 'خطة المحتوى • $platform',
        ));
      }
    }

    final jobs = <Future<void>>[];
    if (policy.allows(CodexPermission.viewTasks) ||
        policy.allows(CodexPermission.manageTasks)) {
      jobs.add(loadTasks());
    }
    // Production SELECT policies also grant scoped reads to project managers.
    if (policy.allows(CodexPermission.viewProjects) ||
        policy.allows(CodexPermission.manageProjects)) {
      jobs.add(loadProjects());
    }
    if (policy.allows(CodexPermission.viewSocial)) jobs.add(loadSocial());
    await Future.wait(jobs);
    events.sort((a, b) => a.date.compareTo(b.date));
    return events;
  }

  Future<void> _openEvent(_CalendarEvent event) async {
    final statusLabels = <String, String>{
      'todo': 'جديدة', 'in_progress': 'قيد التنفيذ', 'blocked': 'متوقفة',
      'done': 'مكتملة', 'cancelled': 'ملغاة', 'idea': 'فكرة',
      'draft': 'مسودة', 'approved': 'معتمدة', 'scheduled': 'مجدولة',
      'published': 'منشورة', 'planned': 'مخطط', 'active': 'نشط',
      'on_hold': 'متوقف مؤقتًا', 'completed': 'مكتمل',
    };
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(_kindIcon(event.kind), color: _kindColor(event.kind, context)),
                const SizedBox(width: 10),
                Text(_kindLabel(event.kind), style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 14),
              Text(event.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(_dateLabel(event.date), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              if (event.subtitle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(codexText(context, event.subtitle)),
              ],
              if (event.status.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('${codexText(context, 'الحالة')}: ${codexText(context, statusLabels[event.status] ?? event.status)}'),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    switch (event.kind) {
                      case _CalendarKind.task:
                        context.go(event.id.isEmpty ? '/tasks' : '/tasks?taskId=${Uri.encodeComponent(event.id)}');
                        break;
                      case _CalendarKind.project:
                        if (event.id.isNotEmpty) context.go('/projects/${event.id}/lifecycle');
                        else context.go('/projects');
                        break;
                      case _CalendarKind.social:
                        context.go('/social');
                        break;
                    }
                  },
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: Text(switch (event.kind) {
                    _CalendarKind.task => 'فتح المهام',
                    _CalendarKind.project => 'فتح المشروع',
                    _CalendarKind.social => 'فتح مركز المحتوى',
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _refresh() => setState(() => _future = _loadEvents());
  void _moveMonth(int amount) {
    setState(() {
      if (_weekView) {
        _selected = _selected.add(Duration(days: amount * 7));
        _month = DateTime(_selected.year, _selected.month);
      } else {
        _month = DateTime(_month.year, _month.month + amount);
        if (_selected.month != _month.month || _selected.year != _month.year) {
          _selected = DateTime(_month.year, _month.month, 1);
        }
      }
    });
  }

  String _monthName(DateTime date) {
    const months = ['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'];
    return '${months[date.month - 1]} ${date.year}';
  }

  String _dateLabel(DateTime date) {
    const days = ['الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت','الأحد'];
    return '${days[date.weekday - 1]}، ${date.day} ${_monthName(date)}';
  }

  Color _kindColor(_CalendarKind kind, BuildContext context) => switch (kind) {
    _CalendarKind.task => Theme.of(context).colorScheme.primary,
    _CalendarKind.project => const Color(0xFF0F9D83),
    _CalendarKind.social => const Color(0xFF9B6ADE),
  };

  IconData _kindIcon(_CalendarKind kind) => switch (kind) {
    _CalendarKind.task => Icons.task_alt_rounded,
    _CalendarKind.project => Icons.account_tree_outlined,
    _CalendarKind.social => Icons.campaign_outlined,
  };

  String _kindLabel(_CalendarKind kind) => switch (kind) {
    _CalendarKind.task => 'المهام',
    _CalendarKind.project => 'المشروعات',
    _CalendarKind.social => 'المحتوى',
  };

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canSeeAnything = policy != null && (
      policy.allows(CodexPermission.viewTasks) ||
      policy.allows(CodexPermission.viewProjects) ||
      policy.allows(CodexPermission.viewSocial)
    );
    if (!canSeeAnything) {
      return Scaffold(body: Center(child: Text(codexText(context, 'ليس لديك صلاحية لعرض التقويم.'))));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(codexText(context, 'التقويم الموحد')),
        actions: [IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh_rounded))],
      ),
      body: FutureBuilder<List<_CalendarEvent>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
          if (snapshot.hasError) {
            return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.calendar_month_outlined, size: 42),
                const SizedBox(height: 12),
                Text(codexText(context, 'تعذر تحميل أحداث التقويم')),
                const SizedBox(height: 6),
                Text('${snapshot.error}', textAlign: TextAlign.center),
                TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
              ]),
            ));
          }
          final events = (snapshot.data ?? [])
              .where((event) => _visibleKinds.contains(event.kind)).toList();
          final dayEvents = events.where((event) => DateUtils.isSameDay(event.date, _selected)).toList();
          final weekStart = DateUtils.dateOnly(_selected)
              .subtract(Duration(days: _selected.weekday - 1));
          final firstWeekday = _weekView ? 0 : DateTime(_month.year, _month.month, 1).weekday - 1;
          final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
          final cellCount = _weekView ? 7 : ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              _CalendarHero(total: events.length, selected: dayEvents.length, today: events.where((event) => DateUtils.isSameDay(event.date, DateTime.now())).length),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final kind in _CalendarKind.values)
                  FilterChip(
                    selected: _visibleKinds.contains(kind),
                    avatar: Icon(_kindIcon(kind), size: 17, color: _kindColor(kind, context)),
                    label: Text(_kindLabel(kind)),
                    onSelected: (selected) => setState(() {
                      if (selected) { _visibleKinds.add(kind); } else { _visibleKinds.remove(kind); }
                    }),
                  ),
              ]),
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    LayoutBuilder(builder: (context, constraints) {
                      final compact = constraints.maxWidth < 430;
                      final monthControls = Row(children: [
                        IconButton(onPressed: () => _moveMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
                        Expanded(child: Center(child: Text(_monthName(_month), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)))),
                        IconButton(onPressed: () => _moveMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
                      ]);
                      final viewControls = Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        IconButton(
                          tooltip: _weekView ? codexText(context, 'عرض الشهر') : codexText(context, 'عرض الأسبوع'),
                          onPressed: () => setState(() => _weekView = !_weekView),
                          icon: Icon(_weekView ? Icons.calendar_view_month_rounded : Icons.view_week_rounded),
                        ),
                        TextButton(onPressed: () => setState(() {
                          _month = DateTime(DateTime.now().year, DateTime.now().month);
                          _selected = DateUtils.dateOnly(DateTime.now());
                        }), child: Text(codexText(context, 'اليوم'))),
                      ]);
                      return compact
                          ? Column(children: [monthControls, viewControls])
                          : Row(children: [
                              IconButton(onPressed: () => _moveMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
                              Expanded(child: Center(child: Text(_monthName(_month), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)))),
                              IconButton(onPressed: () => _moveMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
                              IconButton(
                                tooltip: _weekView ? codexText(context, 'عرض الشهر') : codexText(context, 'عرض الأسبوع'),
                                onPressed: () => setState(() => _weekView = !_weekView),
                                icon: Icon(_weekView ? Icons.calendar_view_month_rounded : Icons.view_week_rounded),
                              ),
                              TextButton(onPressed: () => setState(() {
                                _month = DateTime(DateTime.now().year, DateTime.now().month);
                                _selected = DateUtils.dateOnly(DateTime.now());
                              }), child: Text(codexText(context, 'اليوم'))),
                            ]);
                    }),
                    const SizedBox(height: 8),
                    const Row(children: [
                      _Weekday('اثن'), _Weekday('ثلا'), _Weekday('أرب'), _Weekday('خمي'), _Weekday('جمع'), _Weekday('سبت'), _Weekday('أحد'),
                    ]),
                    const SizedBox(height: 6),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: cellCount,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 5, crossAxisSpacing: 5, childAspectRatio: 1.08),
                      itemBuilder: (context, index) {
                        final day = index - firstWeekday + 1;
                        if (!_weekView && (day < 1 || day > daysInMonth)) return const SizedBox.shrink();
                        final date = _weekView ? weekStart.add(Duration(days: index)) : DateTime(_month.year, _month.month, day);
                        final selected = DateUtils.isSameDay(date, _selected);
                        final today = DateUtils.isSameDay(date, DateTime.now());
                        final count = events.where((event) => DateUtils.isSameDay(event.date, date)).length;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => _selected = date),
                          child: Container(
                            decoration: BoxDecoration(
                              color: selected ? Theme.of(context).colorScheme.primary : (today ? Theme.of(context).colorScheme.primary.withOpacity(.08) : Colors.transparent),
                              borderRadius: BorderRadius.circular(12),
                              border: today && !selected ? Border.all(color: Theme.of(context).colorScheme.primary.withOpacity(.45)) : null,
                            ),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text('${date.day}', style: TextStyle(fontWeight: selected || today ? FontWeight.w900 : FontWeight.w500, color: selected ? Colors.white : null)),
                              const SizedBox(height: 3),
                              if (count > 0) Container(
                                width: 5, height: 5,
                                decoration: BoxDecoration(color: selected ? Colors.white : Theme.of(context).colorScheme.primary, shape: BoxShape.circle),
                              ) else const SizedBox(height: 5),
                            ]),
                          ),
                        );
                      },
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: Text(_dateLabel(_selected), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                Text('${dayEvents.length} ${codexText(context, 'حدث')}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
              ]),
              const SizedBox(height: 10),
              if (dayEvents.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.45), borderRadius: BorderRadius.circular(16)),
                  child: Column(children: [
                    Icon(Icons.event_available_outlined, size: 34),
                    SizedBox(height: 8),
                    Text(codexText(context, 'اليوم ده هادي… مفيش مواعيد مسجلة.'), style: TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                )
              else
                for (final event in dayEvents)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: Theme.of(context).colorScheme.surface,
                    elevation: 0,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withOpacity(.7))),
                    child: ListTile(
                      leading: Container(
                        width: 42, height: 42,
                        decoration: BoxDecoration(color: _kindColor(event.kind, context).withOpacity(.11), borderRadius: BorderRadius.circular(13), border: Border.all(color: _kindColor(event.kind, context).withOpacity(.14))),
                        child: Icon(_kindIcon(event.kind), color: _kindColor(event.kind, context)),
                      ),
                      title: Text(codexText(context, event.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)),
                      subtitle: Text(codexText(context, event.subtitle.isEmpty ? event.status : event.subtitle), maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      trailing: Text('${event.date.hour.toString().padLeft(2, '0')}:${event.date.minute.toString().padLeft(2, '0')}', style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()])),
                      onTap: () => _openEvent(event),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _CalendarHero extends StatelessWidget {
  const _CalendarHero({required this.total, required this.selected, required this.today});
  final int total, selected, today;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: theme.dividerColor.withOpacity(.7))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.09), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.calendar_month_rounded, color: theme.colorScheme.primary)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(codexText(context, 'مركز العمليات / الجدول الزمني'), style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w900, letterSpacing: .5)),
            const SizedBox(height: 4),
            Text(codexText(context, 'التقويم الموحد'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          ])),
        ]),
        const SizedBox(height: 8),
        Text(codexText(context, 'شوف المهام ومواعيد تسليم المشاريع وأحداث المحتوى في جدول واحد، وحدد اليوم لمراجعة تفاصيله.'), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
        const SizedBox(height: 13),
        LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth < 420 ? 2 : 3;
          const gap = 8.0;
          final itemWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
          final metrics = <Widget>[
            _CalendarMetric(label: codexText(context, 'كل الأحداث'), value: total, icon: Icons.event_note_rounded),
            _CalendarMetric(label: codexText(context, 'أحداث اليوم'), value: today, icon: Icons.today_rounded),
            _CalendarMetric(label: codexText(context, 'اليوم المحدد'), value: selected, icon: Icons.event_available_outlined),
          ];
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final metric in metrics) SizedBox(width: itemWidth, child: metric)],
          );
        }),
      ]),
    );
  }
}
class _CalendarMetric extends StatelessWidget {
  const _CalendarMetric({required this.label, required this.value, required this.icon});
  final String label;
  final int value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.42), borderRadius: BorderRadius.circular(13)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 17, color: Theme.of(context).colorScheme.primary),
      const SizedBox(height: 5),
      Text('$value', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
    ]),
  );
}
class _Weekday extends StatelessWidget {
  const _Weekday(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Center(child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant))),
  );
}
