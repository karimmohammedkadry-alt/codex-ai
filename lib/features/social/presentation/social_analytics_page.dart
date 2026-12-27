import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';

class SocialAnalyticsPage extends ConsumerStatefulWidget {
  const SocialAnalyticsPage({required this.canView, super.key});
  final bool canView;

  @override
  ConsumerState<SocialAnalyticsPage> createState() => _SocialAnalyticsPageState();
}

class _SocialAnalyticsPageState extends ConsumerState<SocialAnalyticsPage> {
  late Future<_SocialAnalyticsData> _future;
  DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());
  String _selectedAccountId = '__all__';

  String get _dateKey => _key(_selectedDate);

  @override
  void initState() {
    super.initState();
    _future = widget.canView ? _load() : Future.value(const _SocialAnalyticsData([], [], [], [], [], [], []));
  }

  @override
  void didUpdateWidget(covariant SocialAnalyticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.canView && widget.canView) {
      _future = _load();
    } else if (oldWidget.canView && !widget.canView) {
      _future = Future.value(const _SocialAnalyticsData([], [], [], [], [], [], []));
    }
  }

  String _key(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  String _syncSummary(Map<String, dynamic> account) {
    final lastSyncedAt = DateTime.tryParse(account['last_synced_at']?.toString() ?? '');
    final localTime = lastSyncedAt?.toLocal();
    final syncTime = localTime == null
        ? codexText(context, 'لم تتم مزامنة رسمية بعد')
        : '${localTime.year.toString().padLeft(4, '0')}-${localTime.month.toString().padLeft(2, '0')}-${localTime.day.toString().padLeft(2, '0')} ${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';
    final hasSyncIssue = account['last_sync_error'] != null &&
        account['last_sync_error'].toString().trim().isNotEmpty;
    final status = hasSyncIssue
        ? codexText(context, 'يحتاج مراجعة')
        : codexText(context, 'آخر مزامنة');
    return '${_platform(account['platform'] as String?)} • $status: $syncTime';
  }

  Future<_SocialAnalyticsData> _load() async {
    if (!widget.canView) return const _SocialAnalyticsData([], [], [], [], [], [], []);
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('تعذر الاتصال بالخدمة');
    final localToday = DateUtils.dateOnly(DateTime.now());
    final from = _key(localToday.subtract(const Duration(days: 90)));
    final publishedFrom = DateTime(localToday.year, localToday.month, localToday.day)
        .subtract(const Duration(days: 90)).toUtc().toIso8601String();
    Future<List<Map<String, dynamic>>> loadPagedRows(
      Future<List<dynamic>> Function(int from, int to) fetch,
    ) async {
      const pageSize = 500;
      final output = <Map<String, dynamic>>[];
      var offset = 0;
      while (true) {
        final page = await fetch(offset, offset + pageSize - 1);
        output.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < pageSize) break;
        offset += page.length;
      }
      return output;
    }

    final values = await Future.wait<List<Map<String, dynamic>>>([
      loadPagedRows((fromIndex, toIndex) async => await db.from('social_accounts')
          .select('id,platform,display_name,connection_status,last_synced_at,last_sync_error')
          .eq('is_active', true).order('display_name').order('id')
          .range(fromIndex, toIndex)),
      loadPagedRows((fromIndex, toIndex) async => await db.from('social_account_insights_daily')
          .select().gte('metric_date', from).order('metric_date', ascending: false).order('id')
          .range(fromIndex, toIndex)),
      loadPagedRows((fromIndex, toIndex) async => await db.from('social_posts')
          .select('id,social_account_id,platform,title,caption,content_type,status,published_at,post_url')
          .eq('status', 'published').gte('published_at', publishedFrom)
          .order('published_at', ascending: false).order('id')
          .range(fromIndex, toIndex)),
      loadPagedRows((fromIndex, toIndex) async => await db.from('social_post_metrics_daily')
          .select().gte('metric_date', from).order('metric_date', ascending: false).order('id')
          .range(fromIndex, toIndex)),
      loadPagedRows((fromIndex, toIndex) async => await db.from('social_campaigns')
          .select('id,name,platform,currency,status,budget').order('id')
          .range(fromIndex, toIndex)),
      loadPagedRows((fromIndex, toIndex) async => await db.from('social_campaign_metrics')
          .select().order('metric_date', ascending: false).order('id')
          .range(fromIndex, toIndex)),
      loadPagedRows((fromIndex, toIndex) async => await db.from('social_account_metrics')
          .select().gte('metric_date', from).order('metric_date', ascending: false).order('id')
          .range(fromIndex, toIndex)),
    ]);
    return _SocialAnalyticsData(
      values[0], values[1], values[2], values[3], values[4], values[5], values[6],
    );
  }

  void _refresh() {
    if (!mounted || !widget.canView) return;
    setState(() => _future = _load());
  }

  double? _number(Map<String, dynamic>? row, String key) {
    final value = row?[key];
    return value is num ? value.toDouble() : null;
  }

  String _format(double? value) {
    if (value == null) return 'غير متاح';
    final n = value.round();
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  String _platform(String? value) => switch (value) {
    'facebook' => 'Facebook',
    'instagram' => 'Instagram',
    'tiktok' => 'TikTok',
    _ => value ?? 'منصة أخرى',
  };

  Map<String, dynamic>? _findByDate(
    List<Map<String, dynamic>> rows,
    String accountId,
    String date,
  ) {
    for (final row in rows) {
      if (row['social_account_id'] == accountId && row['metric_date'] == date) {
        return row;
      }
    }
    return null;
  }

  Map<String, dynamic>? _accountMetricFor(
    _SocialAnalyticsData data,
    String accountId,
    String date,
  ) {
    final official = _findByDate(data.dailyAccountMetrics, accountId, date);
    if (official != null) return official;
    final manual = _findByDate(data.manualAccountMetrics, accountId, date);
    if (manual != null) {
      return {
        ...manual,
        'interactions': manual['engagements'],
        'source': 'manual',
      };
    }
    return null;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateUtils.dateOnly(DateTime.now()).subtract(const Duration(days: 90)),
      lastDate: DateUtils.dateOnly(DateTime.now()),
      helpText: codexText(context, 'اختر يوم التحليل'),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = DateUtils.dateOnly(picked));
    }
  }

  Map<String, double> _sumCurrency(
    List<Map<String, dynamic>> campaigns,
    List<Map<String, dynamic>> metrics,
    String key,
  ) {
    final result = <String, double>{};
    for (final campaign in campaigns) {
      final rows = metrics.where((m) => m['campaign_id'] == campaign['id']);
      final amount = rows.fold<double>(
        0,
        (sum, row) => sum + (_number(row, key) ?? 0),
      );
      final currency = campaign['currency'] as String? ?? 'غير محدد';
      result[currency] = (result[currency] ?? 0) + amount;
    }
    return result;
  }

  String _formatCurrency(Map<String, double> values) {
    if (values.isEmpty) return 'لا توجد بيانات';
    final entries = values.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    return entries.map((e) => '${e.key} ${e.value.toStringAsFixed(0)}').join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.canView) {
      return Center(child: Text(codexText(context, 'ليس لديك صلاحية عرض تحليلات السوشيال.')));
    }
    return FutureBuilder<_SocialAnalyticsData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const CodexLoadingSkeleton();
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.error_outline_rounded, size: 40),
                const SizedBox(height: 8),
                Text(codexText(context, 'تعذر تحميل التحليلات. تحقق من الاتصال وحاول مرة أخرى.'), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: Text(codexText(context, 'إعادة المحاولة')),
                ),
              ]),
            ),
          );
        }

        final data = snapshot.data!;
        final accounts = data.accounts;
        final effectiveAccountId = accounts.any((a) => a['id'] == _selectedAccountId)
            ? _selectedAccountId
            : '__all__';
        final selectedAccounts = effectiveAccountId == '__all__'
            ? accounts
            : accounts.where((a) => a['id'] == effectiveAccountId).toList();
        final accountMetrics = selectedAccounts
            .map((a) => _accountMetricFor(data, a['id'] as String, _dateKey))
            .whereType<Map<String, dynamic>>()
            .toList();
        final previousDate = _key(_selectedDate.subtract(const Duration(days: 1)));
        final previousMetrics = selectedAccounts
            .map((a) => _accountMetricFor(data, a['id'] as String, previousDate))
            .whereType<Map<String, dynamic>>()
            .toList();

        double? total(List<Map<String, dynamic>> rows, String key) {
          final available = rows.map((r) => _number(r, key)).whereType<double>().toList();
          if (available.isEmpty) return null;
          return available.fold<double>(0, (sum, value) => sum + value);
        }

        final followers = total(accountMetrics, 'followers');
        final reach = total(accountMetrics, 'reach');
        final impressions = total(accountMetrics, 'impressions');
        final interactions = total(accountMetrics, 'interactions');
        final previousReach = total(previousMetrics, 'reach');
        final reachChange = reach != null && previousReach != null
            ? reach - previousReach
            : null;

        final selectedIds = selectedAccounts.map((a) => a['id']).toSet();
        final postsForDay = data.posts.where((post) {
          final publishedAt = DateTime.tryParse(post['published_at'] as String? ?? '');
          return publishedAt != null &&
              _key(DateUtils.dateOnly(publishedAt.toLocal())) == _dateKey &&
              selectedIds.contains(post['social_account_id']);
        }).toList();

        final campaignSpend = _sumCurrency(data.campaigns, data.campaignMetrics, 'spend');
        final campaignRevenue = _sumCurrency(data.campaigns, data.campaignMetrics, 'revenue');
        final campaignLeads = _sumCurrency(data.campaigns, data.campaignMetrics, 'leads');
        final campaignRoas = <String, double>{};
        for (final currency in {...campaignSpend.keys, ...campaignRevenue.keys}) {
          final spend = campaignSpend[currency] ?? 0;
          if (spend > 0) campaignRoas[currency] = (campaignRevenue[currency] ?? 0) / spend;
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _AnalyticsHero(
              accountCount: selectedAccounts.length,
              onRefresh: _refresh,
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  DropdownButtonFormField<String>(
                    value: effectiveAccountId,
                    decoration: InputDecoration(
                      labelText: codexText(context, 'الحساب / المنصة'),
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.account_circle_outlined),
                    ),
                    items: [
                      DropdownMenuItem(value: '__all__', child: Text(codexText(context, 'كل الحسابات'))),
                      for (final account in accounts)
                        DropdownMenuItem(
                          value: account['id'] as String,
                          child: Text('${account['display_name']} — ${_platform(account['platform'] as String?)}'),
                        ),
                    ],
                    onChanged: (value) => setState(() => _selectedAccountId = value ?? '__all__'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text('${codexText(context, 'تاريخ التحليل')}: $_dateKey'),
                  ),
                  const SizedBox(height: 8),
                  Text(codexText(context, 'اختر الحساب واليوم لعرض الأرقام المسجلة والمنشورات التي نُشرت في هذا التاريخ.'),
                    style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.5),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            if (accounts.isEmpty)
              Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(codexText(context, 'أضف حساب Facebook أو Instagram أو TikTok أولًا لبدء التحليل.')),
                ),
              )
            else ...[
              _sectionTitle(context, 'أداء الحساب في اليوم المحدد'),
              _metricGrid([
                ('المتابعون', _format(followers)),
                ('الوصول', _format(reach)),
                ('مرات الظهور', _format(impressions)),
                ('التفاعلات', _format(interactions)),
              ]),
              const SizedBox(height: 10),
              if (accountMetrics.any((row) => row['metrics_basis'] == 'lifetime_snapshot'))
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text(
                    'تنبيه: بعض الأرقام المعروضة لتيك توك هي عدادات تراكمية تم التقاطها في هذا اليوم، وليست عدد المشاهدات أو التفاعلات الجديدة خلال اليوم نفسه.',
                    style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.5),
                  ),
                ),
              _dailyReachTrend(data, selectedAccounts),
              if (reachChange != null)
                Card(
                  child: ListTile(
                    leading: Icon(
                      reachChange >= 0 ? Icons.trending_up : Icons.trending_down,
                      color: reachChange >= 0 ? Colors.green : Colors.orange,
                    ),
                    title: Text(codexText(context, 'تغير الوصول مقارنة باليوم السابق')),
                    subtitle: Text('${reachChange >= 0 ? '+' : ''}${_format(reachChange)}'),
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(codexText(context, 'حالة الربط والمزامنة'),
                        style: TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    for (final account in selectedAccounts)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          account['connection_status'] == 'oauth_connected'
                              ? Icons.link_rounded
                              : Icons.link_off_rounded,
                        ),
                        title: Text(account['display_name'] as String? ?? codexText(context, 'حساب')),
                        subtitle: Text(_syncSummary(account)),
                      ),
                  ]),
                ),
              ),
              _sectionTitle(context, 'منشورات اليوم (${postsForDay.length})'),
              if (postsForDay.isEmpty)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(codexText(context, 'لا توجد منشورات مسجلة كمنشورة في هذا اليوم. تأكد من تاريخ النشر المسجل للحساب.')),
                  ),
                ),
              for (final post in postsForDay)
                _postCard(post, data.postMetrics, _dateKey),
              _sectionTitle(context, 'تشخيص الحساب واقتراحات التحسين'),
              _diagnosisCard(accountMetrics, reach, interactions, postsForDay.length),
              const SizedBox(height: 12),
              _sectionTitle(context, 'أداء الحملات الإعلانية'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _MetricLine('إجمالي الإنفاق', _formatCurrency(campaignSpend)),
                    _MetricLine('الإيراد المنسوب', _formatCurrency(campaignRevenue)),
                    _MetricLine('العملاء المحتملون', _formatCurrency(campaignLeads)),
                    _MetricLine(
                      'ROAS حسب العملة',
                      campaignRoas.isEmpty
                          ? 'لا توجد بيانات'
                          : campaignRoas.entries.map((e) => '${e.key} ${e.value.toStringAsFixed(2)}x').join(' • '),
                    ),
                    const SizedBox(height: 6),
                    Text(codexText(context, 'يتم عرض بيانات الحملات المسجلة فقط. لا يتم تشغيل الإعلانات أو جمع ميزانياتها تلقائيًا.'),
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ]),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _dailyReachTrend(
    _SocialAnalyticsData data,
    List<Map<String, dynamic>> accounts,
  ) {
    final accountIds = accounts.map((a) => a['id']).toSet();
    final days = List.generate(
      7,
      (index) => _selectedDate.subtract(Duration(days: 6 - index)),
    );
    final values = days.map((day) {
      final date = _key(day);
      final rows = data.dailyAccountMetrics.where((row) =>
          accountIds.contains(row['social_account_id']) && row['metric_date'] == date);
      final available = rows.map((row) => _number(row, 'reach')).whereType<double>().toList();
      if (available.isEmpty) return (day, null as double?);
      return (day, available.fold<double>(0, (sum, value) => sum + value));
    }).toList();
    final maxValue = values.map((v) => v.$2 ?? 0).fold<double>(0, (a, b) => a > b ? a : b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(codexText(context, 'الوصول خلال آخر 7 أيام حتى التاريخ المحدد'),
              style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          SizedBox(
            height: 132,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final item in values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            item.$2 == null ? '—' : _format(item.$2),
                            style: const TextStyle(fontSize: 9),
                            maxLines: 1,
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: item.$2 == null || maxValue == 0
                                ? 4
                                : (72 * item.$2! / maxValue).clamp(4, 72).toDouble(),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('${item.$1.day}/${item.$1.month}',
                              style: const TextStyle(fontSize: 9)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(codexText(context, 'الفراغ يعني أن المنصة لم توفر لقطة وصول لهذا اليوم؛ لا يتم تحويل البيانات المفقودة إلى صفر.'),
            style: TextStyle(fontSize: 10, color: Colors.grey),
          ),
        ]),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4, top: 10, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
  );

  Widget _metricGrid(List<(String, String)> values) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 560 ? 3 : 2;
      return GridView.builder(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: values.length,
    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      mainAxisExtent: constraints.maxWidth < 360 ? 88 : 96,
    ),
    itemBuilder: (context, index) => Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(values[index].$1, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 5),
            Text(values[index].$2,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    ),
    );
    },
  );

  Widget _postCard(
    Map<String, dynamic> post,
    List<Map<String, dynamic>> metrics,
    String date,
  ) {
    Map<String, dynamic>? metric;
    for (final row in metrics) {
      if (row['social_post_id'] == post['id'] && row['metric_date'] == date) {
        metric = row;
        break;
      }
    }
    final views = _number(metric, 'views');
    final reach = _number(metric, 'reach');
    final likes = _number(metric, 'likes');
    final comments = _number(metric, 'comments');
    final shares = _number(metric, 'shares');
    final saves = _number(metric, 'saves');
    final interactions = _number(metric, 'interactions');
    final engagementRate = _number(metric, 'engagement_rate');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(post['title'] as String? ?? codexText(context, 'منشور بدون عنوان'),
              style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text('${_platform(post['platform'] as String?)} • ${post['content_type'] ?? codexText(context, 'محتوى')}',
              style: const TextStyle(fontSize: 12, color: Colors.grey)),
          if ((post['caption'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(post['caption'] as String, maxLines: 3, overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _smallMetric('Views', views),
            _smallMetric('Reach', reach),
            _smallMetric('Likes', likes),
            _smallMetric('Comments', comments),
            _smallMetric('Shares', shares),
            _smallMetric('Saves', saves),
            _smallMetric('Interactions', interactions),
            Chip(label: Text('${codexText(context, 'معدل التفاعل')}: ${engagementRate == null ? codexText(context, 'غير متاح') : '${engagementRate.toStringAsFixed(2)}%'}')),
          ]),
          if (metric == null)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(codexText(context, 'لا توجد لقطة أداء لهذا المنشور في اليوم المحدد.'),
                  style: TextStyle(fontSize: 11, color: Colors.grey)),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'طريقة التسجيل: ${metric['source'] == 'platform_api' ? 'منصة التواصل' : 'إدخال يدوي'} • '
                'وقت الالتقاط: ${metric['captured_at'] ?? 'غير مسجل'} • '
                '${metric['metrics_basis'] == 'lifetime_snapshot' ? 'عداد تراكمي وقت الالتقاط، وليس نتيجة اليوم وحده' : 'مؤشر يومي'}',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _smallMetric(String label, double? value) =>
      Chip(label: Text('$label: ${_format(value)}'));

  Widget _diagnosisCard(
    List<Map<String, dynamic>> rows,
    double? reach,
    double? interactions,
    int postsCount,
  ) {
    final hasData = rows.isNotEmpty;
    final engagementRate = reach != null && reach > 0 && interactions != null
        ? interactions / reach * 100
        : null;
    final issues = <String>[];
    final suggestions = <String>[];
    if (!hasData) {
      issues.add('لا توجد لقطة أداء محفوظة لهذا اليوم؛ لا يمكن إصدار تشخيص موثوق.');
      suggestions.add('اربط الحساب رسميًا وابدأ المزامنة اليومية، أو سجّل القياسات يدويًا مع توضيح مصدرها.');
    } else {
      if (reach == null) {
        issues.add('لم تُسجل بيانات الوصول لهذا اليوم.');
      } else if (reach == 0) {
        issues.add('الوصول المسجل يساوي صفرًا؛ تحقق من صلاحيات المقياس وتوقيت المزامنة قبل اعتبارها مشكلة في الحساب.');
      }
      if (engagementRate != null && engagementRate < 1) {
        issues.add('معدل التفاعل المحسوب من التفاعلات ÷ الوصول أقل من 1% في هذا اليوم؛ هذه إشارة تستحق المراجعة وليست حكمًا على الحساب.');
        suggestions.add('اختبر افتتاحية أقوى في أول ثانيتين، واجعل فكرة المنشور واضحة قبل طلب التفاعل.');
        suggestions.add('قارن بين صيغ المحتوى المختلفة على عدة أيام قبل تغيير استراتيجية النشر.');
      }
      if (postsCount == 0) {
        suggestions.add('لم يتم تسجيل منشورات منشورة في هذا التاريخ؛ راجع جدول النشر إذا كان النشر مطلوبًا.');
      }
      if (issues.isEmpty) {
        issues.add('لا توجد إشارة سلبية واضحة في المؤشرات المتاحة لهذا اليوم.');
        suggestions.add('استمر في جمع البيانات وقارن النتائج على مدى 7 أيام قبل اتخاذ قرار كبير.');
      }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.fact_check_outlined),
            SizedBox(width: 8),
            Expanded(child: Text(codexText(context, 'قراءة المؤشرات المتاحة'), style: TextStyle(fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 8),
          for (final issue in issues)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.info_outline_rounded, color: Colors.orange),
              title: Text(codexText(context, issue)),
            ),
          const Divider(),
          Text(codexText(context, 'اقتراحات قابلة للتجربة'), style: TextStyle(fontWeight: FontWeight.w800)),
          for (final suggestion in suggestions)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.lightbulb_outline_rounded),
              title: Text(codexText(context, suggestion)),
            ),
          const SizedBox(height: 4),
          Text(codexText(context, 'التشخيص استرشادي ومبني فقط على البيانات المتاحة. انخفاض الوصول وحده لا يثبت وجود حظر خفي أو Shadowban.'),
            style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.5),
          ),
        ]),
      ),
    );
  }
}

class _SocialAnalyticsData {
  const _SocialAnalyticsData(
    this.accounts,
    this.dailyAccountMetrics,
    this.posts,
    this.postMetrics,
    this.campaigns,
    this.campaignMetrics,
    this.manualAccountMetrics,
  );

  final List<Map<String, dynamic>> accounts;
  final List<Map<String, dynamic>> dailyAccountMetrics;
  final List<Map<String, dynamic>> posts;
  final List<Map<String, dynamic>> postMetrics;
  final List<Map<String, dynamic>> campaigns;
  final List<Map<String, dynamic>> campaignMetrics;
  final List<Map<String, dynamic>> manualAccountMetrics;
}

class _MetricLine extends StatelessWidget {
  const _MetricLine(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(children: [
      Expanded(child: Text(label)),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
    ]),
  );
}


class _AnalyticsHero extends StatelessWidget {
  const _AnalyticsHero({required this.accountCount, required this.onRefresh});
  final int accountCount;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D)],
      ),
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: .14), blurRadius: 22, offset: const Offset(0, 10)),
      ],
    ),
    child: Stack(
      children: [
        PositionedDirectional(end: -34, top: -54, child: Icon(Icons.query_stats_rounded, size: 190, color: Colors.white.withValues(alpha: .055))),
        Padding(
          padding: const EdgeInsets.all(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.insights_rounded, color: Color(0xFFBFD4FF), size: 19),
                const SizedBox(width: 8),
                const Expanded(child: Text('CODEX SOCIAL INTELLIGENCE', style: TextStyle(color: Color(0xFFEAF1FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.0))),
                IconButton(onPressed: onRefresh, tooltip: codexText(context, 'تحديث البيانات'), icon: const Icon(Icons.refresh_rounded, color: Colors.white)),
              ]),
              const SizedBox(height: 10),
              Text(codexText(context, 'تحليلات السوشيال'), style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(codexText(context, 'قراءة موحّدة للأداء المسجل، ومقارنة الحسابات، ومتابعة مؤشرات النمو.'), style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
              const SizedBox(height: 15),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white.withValues(alpha: .10))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.account_tree_outlined, color: Color(0xFFBFD4FF), size: 16),
                  const SizedBox(width: 7),
                  Text('${codexText(context, 'الحسابات المحددة')}: $accountCount', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ]),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
