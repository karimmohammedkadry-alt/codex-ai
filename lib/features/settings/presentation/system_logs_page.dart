import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/theme/codex_theme.dart';
import '../../../core/widgets/codex_page_header.dart';
import '../../../core/providers/core_providers.dart';

class SystemLogsPage extends ConsumerWidget {
  const SystemLogsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isArabic = Directionality.of(context) == TextDirection.rtl;
    return ref.watch(accessPolicyProvider).when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, __) => const _Denied(),
      data: (policy) => policy.role == CodexRole.owner ? _LogsContent(isArabic: isArabic) : const _Denied(),
    );
  }
}

class _LogsContent extends StatefulWidget {
  const _LogsContent({required this.isArabic});
  final bool isArabic;
  @override
  State<_LogsContent> createState() => _LogsContentState();
}

class _LogsContentState extends State<_LogsContent> {
  String filter = 'all';
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = widget.isArabic;
    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'سجلات النظام' : 'System Logs')),
      body: ValueListenableBuilder<int>(
        valueListenable: AppLogger.revision,
        builder: (context, revision, child) {
          final all = AppLogger.entries;
          final query = _searchQuery.trim().toLowerCase();
          final items = all.where((e) {
            final levelMatches = filter == 'all' ||
                (filter == 'errors' && e.level == AppLogLevel.error) ||
                (filter == 'warnings' && e.level == AppLogLevel.warning);
            final textMatches = query.isEmpty ||
                '${e.message} ${e.details} ${e.location} ${e.cause} ${e.recommendation}'.toLowerCase().contains(query);
            return levelMatches && textMatches;
          }).toList();
          final totalOccurrences = all.fold<int>(0, (sum, entry) => sum + entry.occurrences);
          final errorCount = all.where((e) => e.level == AppLogLevel.error)
              .fold<int>(0, (sum, entry) => sum + entry.occurrences);
          return ListView(
            padding: const EdgeInsets.all(18),
            children: [
              CodexPageHeader(icon: Icons.monitor_heart_outlined, title: ar ? 'حالة النظام وسجلات الأخطاء' : 'System health & logs', subtitle: ar ? 'الأخطاء والتحذيرات التي تم التقاطها أثناء جلسة التطبيق الحالية.' : 'Errors and warnings captured during the current app session.'),
              const SizedBox(height: 14),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 760 ? 3 : constraints.maxWidth >= 420 ? 2 : 1;
                const gap = 8.0;
                final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  SizedBox(width: width, child: _Metric(label: ar ? 'كل السجلات' : 'All', count: totalOccurrences, icon: Icons.receipt_long_outlined)),
                  SizedBox(width: width, child: _Metric(label: ar ? 'أخطاء' : 'Errors', count: errorCount, icon: Icons.error_outline, danger: true)),
                  SizedBox(width: width, child: _Metric(label: ar ? 'تحذيرات' : 'Warnings', count: totalOccurrences - errorCount, icon: Icons.warning_amber_rounded)),
                ]);
              }),
              const SizedBox(height: 12),
              Card(child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(ar
                  ? 'تنبيه حول التغطية: هذه النسخة تعرض السجلات التي التقطها التطبيق منذ فتحه، بحد أقصى 500 سجل. لا تشمل سجلات الخادم أو الأحداث السابقة، ولا تُحفظ بعد إغلاق التطبيق.'
                  : 'Coverage: this version shows entries captured since app launch, up to 500. It does not include server-side or previous events and is not retained after the app closes.',
                  style: Theme.of(context).textTheme.bodySmall),
              )),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _searchQuery = value),
                textDirection: Directionality.of(context),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: ar ? 'ابحث في الرسالة أو المكان أو التفاصيل' : 'Search message, location or details',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(label: Text(ar ? 'الكل' : 'All'), selected: filter == 'all', onSelected: (_) => setState(() => filter = 'all')),
                  FilterChip(label: Text(ar ? 'الأخطاء' : 'Errors'), selected: filter == 'errors', onSelected: (_) => setState(() => filter = 'errors')),
                  FilterChip(label: Text(ar ? 'التحذيرات' : 'Warnings'), selected: filter == 'warnings', onSelected: (_) => setState(() => filter = 'warnings')),
                ],
              ),
              const SizedBox(height: 12),
              if (items.isEmpty)
                Card(child: Padding(
                  padding: const EdgeInsets.all(26),
                  child: Column(children: [
                    const Icon(Icons.check_circle_outline, size: 38, color: CodexColors.primary),
                    const SizedBox(height: 8),
                    Text(ar ? 'لا توجد سجلات في هذا العرض' : 'No entries in this view', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ))
              else
                ...items.map((entry) => _EntryCard(entry: entry, isArabic: ar)),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  onPressed: all.isEmpty ? null : () => _clear(context, ar),
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: Text(ar ? 'مسح سجلات الجلسة' : 'Clear session logs'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _clear(BuildContext context, bool ar) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(ar ? 'مسح السجلات؟' : 'Clear logs?'),
        content: Text(ar ? 'سيتم مسح سجلات الجلسة الحالية فقط.' : 'Only current session entries will be cleared.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(ar ? 'إلغاء' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(ar ? 'مسح' : 'Clear')),
        ],
      ),
    );
    if (yes == true) AppLogger.clearSessionEntries();
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.isArabic});
  final AppLogEntry entry;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final error = entry.level == AppLogLevel.error;
    final accent = error ? colors.error : Colors.orange.shade800;
    final time = entry.occurredAt.toLocal().toString().split('.').first;
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsetsDirectional.fromSTEB(14, 7, 10, 7),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withOpacity(.09),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            error ? Icons.error_outline_rounded : Icons.warning_amber_rounded,
            color: accent,
          ),
        ),
        title: Text(
          entry.message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            '${error ? (isArabic ? 'خطأ' : 'Error') : (isArabic ? 'تحذير' : 'Warning')} • $time${entry.occurrences > 1 ? ' • ${isArabic ? 'تكررت' : 'Repeated'} ${entry.occurrences} ${isArabic ? 'مرات' : 'times'}' : ''}',
          ),
        ),
        trailing: Icon(Icons.expand_more_rounded, color: colors.onSurfaceVariant),
        children: [
          _Detail(label: isArabic ? 'المكان' : 'Location', value: entry.location),
          if (entry.occurrences > 1)
            _Detail(label: isArabic ? 'أول ظهور' : 'First seen', value: entry.firstOccurredAt.toLocal().toString().split('.').first),
          _Detail(label: isArabic ? 'السبب المحتمل' : 'Likely cause', value: entry.cause),
          _Detail(label: isArabic ? 'الحل المقترح' : 'Suggested resolution', value: entry.recommendation),
          if (entry.details.isNotEmpty)
            _Detail(label: isArabic ? 'تفاصيل الخطأ' : 'Error details', value: entry.details),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      SelectableText(value, style: Theme.of(context).textTheme.bodySmall),
    ]),
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.count,
    required this.icon,
    this.danger = false,
  });
  final String label;
  final int count;
  final IconData icon;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = danger ? colors.error : colors.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withOpacity(.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accent, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$count',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Denied extends StatelessWidget {
  const _Denied();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('سجلات النظام')),
    body: const Center(child: Text('هذه الصفحة متاحة لمالك النظام فقط.')),
  );
}
