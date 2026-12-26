import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class SocialAccountDashboardPage extends ConsumerStatefulWidget {
  const SocialAccountDashboardPage({required this.accountId, super.key});
  final String accountId;

  @override
  ConsumerState<SocialAccountDashboardPage> createState() => _SocialAccountDashboardPageState();
}

class _SocialAccountDashboardPageState extends ConsumerState<SocialAccountDashboardPage> {
  late Future<_AccountDashboardData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AccountDashboardData> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final values = await Future.wait([
      db.from('social_accounts').select().eq('id', widget.accountId).single(),
      db.from('social_account_insights_daily')
          .select()
          .eq('social_account_id', widget.accountId)
          .order('metric_date', ascending: false)
          .limit(90),
      db.from('social_account_metrics')
          .select()
          .eq('social_account_id', widget.accountId)
          .order('metric_date', ascending: false)
          .limit(90),
      db.from('social_posts')
          .select()
          .eq('social_account_id', widget.accountId)
          .order('created_at', ascending: false)
          .limit(50),
    ]);

    final officialMetrics = (values[1] as List).map((value) {
      final row = Map<String, dynamic>.from(value);
      return <String, dynamic>{
        ...row,
        'engagements': row['interactions'],
        'source': row['source'] ?? 'platform_api',
      };
    }).toList();
    final manualMetrics = (values[2] as List)
        .map((value) => Map<String, dynamic>.from(value))
        .toList();
    final metricsByDate = <String, Map<String, dynamic>>{};
    for (final row in manualMetrics) {
      final date = row['metric_date']?.toString();
      if (date != null) metricsByDate.putIfAbsent(date, () => row);
    }
    // Official provider snapshots take precedence over manual entries for the same day.
    for (final row in officialMetrics) {
      final date = row['metric_date']?.toString();
      if (date != null) metricsByDate[date] = row;
    }
    final mergedMetrics = metricsByDate.values.toList()
      ..sort((a, b) => (b['metric_date'] as String).compareTo(a['metric_date'] as String));

    return _AccountDashboardData(
      Map<String, dynamic>.from(values[0] as Map),
      mergedMetrics,
      (values[3] as List).map((e) => Map<String, dynamic>.from(e)).toList(),
    );
  }

  void _refresh() => setState(() => _future = _load());
  double _value(Map<String, dynamic>? row, String key) => (row?[key] as num?)?.toDouble() ?? 0;
  String _number(num value) {
    final n = value.toInt();
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  String _platform(String? value) => switch (value) {
    'facebook' => 'Facebook', 'instagram' => 'Instagram', 'tiktok' => 'TikTok',
    'linkedin' => 'LinkedIn', 'youtube' => 'YouTube', _ => 'منصة أخرى',
  };

  String _status(String? value) => switch (value) {
    'idea' => 'فكرة', 'draft' => 'مسودة', 'approved' => 'معتمد',
    'scheduled' => 'مجدول', 'published' => 'منشور', 'cancelled' => 'ملغي', _ => 'غير محدد',
  };

  String _connectionLabel(String? value) => switch (value) {
    'oauth_connected' => 'متصل رسميًا',
    'needs_attention' => 'يحتاج مراجعة',
    'disconnected' => 'غير متصل',
    'authorization_required' => 'بانتظار التفويض',
    _ => 'رابط فقط',
  };

  Color _connectionColor(String? value) => switch (value) {
    'oauth_connected' => Colors.green,
    'needs_attention' => Colors.deepOrange,
    'disconnected' => Colors.blueGrey,
    _ => Colors.orange,
  };

  Future<void> _openProfile(String value) async {
    final uri = Uri.tryParse(value);
    if (uri != null && {'https', 'http'}.contains(uri.scheme)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _addMetric(Map<String, dynamic> account) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _AccountMetricDialog(),
    );
    if (values == null) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    try {
      await db.from('social_account_metrics').insert({
        ...values,
        'social_account_id': widget.accountId,
        'recorded_by_uid': uid,
        'source': 'manual',
      });
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ القياس وتحديث لوحة الأداء.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ القياس: $error')));
    }
  }

  Future<void> _connectAccount() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final response = await db.functions.invoke(
        'social-oauth-start',
        body: {'social_account_id': widget.accountId},
      );
      final payload = response.data;
      final authorizationUrl = payload is Map
          ? payload['authorization_url'] as String?
          : null;
      if (response.status < 200 || response.status >= 300 ||
          authorizationUrl == null || authorizationUrl.isEmpty) {
        final message = payload is Map
            ? (payload['message'] ?? payload['error'] ?? 'تعذر بدء الربط الرسمي')
            : 'تعذر بدء الربط الرسمي';
        throw StateError(message.toString());
      }
      final uri = Uri.tryParse(authorizationUrl);
      if (uri == null || uri.scheme != 'https') {
        throw StateError('رابط التفويض الذي أعاده الخادم غير صالح.');
      }
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) throw StateError('تعذر فتح صفحة التفويض في المتصفح.');
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر ربط الحساب: $error')),
        );
      }
    }
  }

  Future<void> _syncAccount() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final response = await db.functions.invoke(
        'social-sync',
        body: {'social_account_id': widget.accountId},
      );
      final payload = response.data;
      if (response.status < 200 || response.status >= 300) {
        final message = payload is Map
            ? (payload['message'] ?? payload['error'] ?? 'تعذرت المزامنة')
            : 'تعذرت المزامنة';
        throw StateError(message.toString());
      }
      if (!mounted) return;
      final message = payload is Map && payload['status'] == 'partial'
          ? 'تمت المزامنة جزئيًا؛ بعض البيانات غير متاحة من المنصة.'
          : 'تمت مزامنة بيانات الحساب والمنشورات.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذرت مزامنة الحساب: $error')),
        );
      }
    }
  }

  Future<void> _deactivate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إيقاف الحساب؟'),
        content: const Text('سيختفي الحساب من القائمة النشطة، ولن تُحذف قياساته أو منشوراته السابقة.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('إيقاف الحساب')),
        ],
      ),
    );
    if (confirmed != true) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.from('social_accounts').update({'is_active': false, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', widget.accountId);
      if (mounted) context.pop();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إيقاف الحساب: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).maybeWhen(
      data: (policy) => policy.allows(CodexPermission.manageSocial),
      orElse: () => false,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('لوحة أداء الصفحة'),
          actions: [IconButton(onPressed: _refresh, tooltip: 'تحديث', icon: const Icon(Icons.refresh_rounded))],
        ),
        body: FutureBuilder<_AccountDashboardData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
            if (snapshot.hasError) return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.error_outline_rounded, size: 42),
                const SizedBox(height: 10),
                Text('تعذر تحميل لوحة الصفحة: ${snapshot.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
              ]),
            ));
            final data = snapshot.data!;
            final account = data.account;
            final latest = data.metrics.isEmpty ? null : data.metrics.first;
            final previous = data.metrics.length < 2 ? null : data.metrics[1];
            final followerChange = _value(latest, 'followers') - _value(previous, 'followers');
            final reach = _value(latest, 'reach');
            final engagement = _value(latest, 'engagements');
            final engagementRate = reach > 0 ? engagement / reach * 100 : 0.0;
            final posts = data.posts;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        CircleAvatar(radius: 25, child: Icon(_platformIcon(account['platform'] as String?))),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(account['display_name'] as String? ?? 'حساب سوشيال', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                          Text('${_platform(account['platform'] as String?)}  •  ${account['handle'] ?? 'اسم المستخدم غير معروف'}', style: Theme.of(context).textTheme.bodySmall),
                        ])),
                        IconButton(tooltip: 'فتح الصفحة الأصلية', onPressed: account['profile_url'] is String && (account['profile_url'] as String).isNotEmpty
                            ? () => _openProfile(account['profile_url'] as String)
                            : null, icon: const Icon(Icons.open_in_new_rounded)),
                      ]),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        _StatusChip(label: _connectionLabel(account['connection_status'] as String?), color: _connectionColor(account['connection_status'] as String?)),
                        _StatusChip(label: latest == null ? 'لا توجد قياسات' : 'آخر قياس: ${latest['metric_date']}', color: Colors.blueGrey),
                      ]),
                      const SizedBox(height: 10),
                      const Text('اسم الحساب المستخرج من الرابط قد يكون مبدئيًا. التحقق من الاسم والبيانات المباشرة يحتاج ربطًا رسميًا من المنصة.', style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.5)),
                      if (canManage) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (['facebook', 'instagram', 'tiktok'].contains(account['platform'])) ...[
                              if (account['connection_status'] == 'oauth_connected')
                                FilledButton.icon(
                                  onPressed: _syncAccount,
                                  icon: const Icon(Icons.sync_rounded),
                                  label: const Text('مزامنة الآن'),
                                ),
                              OutlinedButton.icon(
                                onPressed: _connectAccount,
                                icon: const Icon(Icons.link_rounded),
                                label: Text(account['connection_status'] == 'oauth_connected'
                                    ? 'إعادة الربط'
                                    : 'ربط رسمي بالحساب'),
                              ),
                            ],
                            OutlinedButton.icon(
                              onPressed: _deactivate,
                              icon: const Icon(Icons.pause_circle_outline_rounded),
                              label: const Text('إيقاف الحساب'),
                            ),
                          ],
                        ),
                      ],
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: Text('الأداء المسجل', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
                  if (canManage) FilledButton.tonalIcon(onPressed: () => _addMetric(account), icon: const Icon(Icons.add_chart_rounded), label: const Text('إضافة قياس')),
                ]),
                const SizedBox(height: 10),
                if (latest == null)
                  const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('لا توجد قياسات بعد. أضف أول قياس لبدء متابعة الأداء.')))
                else
                  LayoutBuilder(builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 700 ? 4 : 2;
                    final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
                    return Wrap(spacing: 10, runSpacing: 10, children: [
                      SizedBox(width: width, child: _AnimatedMetric(title: 'المتابعون', value: _number(_value(latest, 'followers')), icon: Icons.people_alt_outlined, color: const Color(0xFF2563EB))),
                      SizedBox(width: width, child: _AnimatedMetric(title: 'الوصول', value: _number(reach), icon: Icons.visibility_outlined, color: const Color(0xFF0D9488))),
                      SizedBox(width: width, child: _AnimatedMetric(title: 'التفاعلات', value: _number(engagement), icon: Icons.favorite_border_rounded, color: const Color(0xFFDB2777))),
                      SizedBox(width: width, child: _AnimatedMetric(title: 'معدل التفاعل', value: '${engagementRate.toStringAsFixed(2)}%', icon: Icons.trending_up_rounded, color: const Color(0xFF7C3AED))),
                      SizedBox(width: width, child: _AnimatedMetric(title: 'مرات الظهور', value: _number(_value(latest, 'impressions')), icon: Icons.bar_chart_rounded, color: const Color(0xFFD97706))),
                      SizedBox(width: width, child: _AnimatedMetric(title: 'زيارات الصفحة', value: _number(_value(latest, 'profile_visits')), icon: Icons.person_search_outlined, color: const Color(0xFF0891B2))),
                      SizedBox(width: width, child: _AnimatedMetric(title: 'عملاء محتملون', value: _number(_value(latest, 'leads_generated')), icon: Icons.group_add_outlined, color: const Color(0xFF4F46E5))),
                      SizedBox(width: width, child: _AnimatedMetric(title: 'تغير المتابعين', value: '${followerChange >= 0 ? '+' : ''}${_number(followerChange.abs())}', icon: Icons.show_chart_rounded, color: followerChange >= 0 ? Colors.green : Colors.red)),
                    ]);
                  }),
                const SizedBox(height: 18),
                Text('إدارة المحتوى المرتبط', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                if (posts.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('لا توجد منشورات مرتبطة بهذه الصفحة حتى الآن. يمكنك إضافتها من تبويب المحتوى.')))
                else
                  for (final post in posts.take(12))
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Icon(post['status'] == 'published' ? Icons.check_rounded : Icons.edit_calendar_outlined)),
                        title: Text(post['title'] as String? ?? 'محتوى بدون عنوان', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${post['content_type'] ?? 'محتوى'} • ${_status(post['status'] as String?)}\n${post['scheduled_at'] ?? post['published_at'] ?? 'بدون موعد مسجل'}'),
                        isThreeLine: true,
                      ),
                    ),
                const SizedBox(height: 18),
                Text('سجل القياسات', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                if (data.metrics.isEmpty)
                  const Text('سيظهر سجل القياسات هنا بعد تسجيل البيانات.')
                else
                  for (final metric in data.metrics)
                    Card(child: ListTile(
                      leading: const Icon(Icons.insights_outlined),
                      title: Text('${metric['metric_date']}  •  ${_number(_value(metric, 'followers'))} متابع'),
                      subtitle: Text('وصول ${_number(_value(metric, 'reach'))}  •  تفاعل ${_number(_value(metric, 'engagements'))}  •  ${metric['source'] == 'manual' ? 'إدخال يدوي' : 'مصدر متصل'}'),
                    )),
              ],
            );
          },
        ),
      ),
    );
  }

  IconData _platformIcon(String? value) => switch (value) {
    'facebook' => Icons.facebook, 'instagram' => Icons.camera_alt_outlined,
    'tiktok' => Icons.music_note_rounded, 'youtube' => Icons.play_circle_outline,
    'linkedin' => Icons.work_outline, _ => Icons.public,
  };
}

class _AccountDashboardData {
  const _AccountDashboardData(this.account, this.metrics, this.posts);
  final Map<String, dynamic> account;
  final List<Map<String, dynamic>> metrics;
  final List<Map<String, dynamic>> posts;
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(30)),
    child: Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
  );
}

class _AnimatedMetric extends StatelessWidget {
  const _AnimatedMetric({required this.title, required this.value, required this.icon, required this.color});
  final String title, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 550),
    curve: Curves.easeOutCubic,
    builder: (context, progress, child) => Opacity(
      opacity: progress,
      child: Transform.translate(offset: Offset(0, 12 * (1 - progress)), child: child),
    ),
    child: Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color),
      const SizedBox(height: 12),
      AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: Text(value, key: ValueKey(value), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
      const SizedBox(height: 3),
      Text(title, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ]))),
  );
}

class _AccountMetricDialog extends StatefulWidget {
  const _AccountMetricDialog();
  @override
  State<_AccountMetricDialog> createState() => _AccountMetricDialogState();
}

class _AccountMetricDialogState extends State<_AccountMetricDialog> {
  final _followers = TextEditingController();
  final _reach = TextEditingController();
  final _impressions = TextEditingController();
  final _visits = TextEditingController();
  final _engagements = TextEditingController();
  final _posts = TextEditingController();
  final _leads = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _followers.dispose(); _reach.dispose(); _impressions.dispose(); _visits.dispose();
    _engagements.dispose(); _posts.dispose(); _leads.dispose();
    super.dispose();
  }

  int _value(TextEditingController controller) => int.tryParse(controller.text.trim()) ?? 0;
  Widget _field(TextEditingController controller, String label) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: TextField(controller: controller, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: AlertDialog(
      title: const Text('تسجيل قياس أداء'),
      content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('تاريخ القياس'), subtitle: Text('${_date.day}/${_date.month}/${_date.year}'), trailing: TextButton(
          onPressed: () async {
            final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)));
            if (picked != null) setState(() => _date = picked);
          },
          child: const Text('تغيير'),
        )),
        _field(_followers, 'عدد المتابعين'),
        _field(_reach, 'الوصول'),
        _field(_impressions, 'مرات الظهور'),
        _field(_visits, 'زيارات الصفحة'),
        _field(_engagements, 'التفاعلات'),
        _field(_posts, 'المنشورات المنشورة'),
        _field(_leads, 'العملاء المحتملون'),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () {
          final controllers = [_followers, _reach, _impressions, _visits, _engagements, _posts, _leads];
          if (controllers.any((c) => c.text.trim().isNotEmpty && (int.tryParse(c.text.trim()) == null || int.parse(c.text.trim()) < 0))) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب أرقامًا صحيحة غير سالبة.')));
            return;
          }
          Navigator.pop(context, {
            'metric_date': _date.toIso8601String().substring(0, 10),
            'followers': _value(_followers), 'reach': _value(_reach),
            'impressions': _value(_impressions), 'profile_visits': _value(_visits),
            'engagements': _value(_engagements), 'posts_published': _value(_posts),
            'leads_generated': _value(_leads),
          });
        }, child: const Text('حفظ القياس')),
      ],
    ),
  );
}
