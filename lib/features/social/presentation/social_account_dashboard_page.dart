import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

String _platform(String? value) => switch (value) {
  'facebook' => 'Facebook', 'instagram' => 'Instagram', 'tiktok' => 'TikTok',
  'linkedin' => 'LinkedIn', 'youtube' => 'YouTube', _ => 'منصة أخرى',
};

String _connectionLabel(String? value) => switch (value) {
  'oauth_connected' => 'متصل رسميًا',
  'needs_attention' => 'يحتاج مراجعة',
  'disconnected' => 'غير متصل',
  'authorization_required' => 'بانتظار التفويض',
  _ => 'رابط فقط',
};

IconData _platformIcon(String? value) => switch (value) {
  'facebook' => Icons.facebook, 'instagram' => Icons.camera_alt_outlined,
  'tiktok' => Icons.music_note_rounded, 'youtube' => Icons.play_circle_outline,
  'linkedin' => Icons.work_outline, _ => Icons.public,
};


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
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted) return _AccountDashboardData({}, const [], const []);
    if (!policy.allows(CodexPermission.viewSocial)) {
      throw StateError('ليس لديك صلاحية عرض بيانات الحساب الاجتماعي.');
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final values = await Future.wait([
      db.from('social_accounts').select().eq('id', widget.accountId).single(),
      db.from('social_account_metrics').select().eq('social_account_id', widget.accountId).order('metric_date', ascending: false).limit(30),
      db.from('social_posts').select().eq('social_account_id', widget.accountId).order('created_at', ascending: false).limit(50),
    ]);
    return _AccountDashboardData(
      Map<String, dynamic>.from(values[0] as Map),
      (values[1] as List).map((e) => Map<String, dynamic>.from(e)).toList(),
      (values[2] as List).map((e) => Map<String, dynamic>.from(e)).toList(),
    );
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }
  double _value(Map<String, dynamic>? row, String key) => (row?[key] as num?)?.toDouble() ?? 0;
  String _number(num value) {
    final n = value.toInt();
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  String _status(String? value) => switch (value) {
    'idea' => 'فكرة', 'draft' => 'مسودة', 'approved' => 'معتمد',
    'scheduled' => 'مجدول', 'published' => 'منشور', 'cancelled' => 'ملغي', _ => 'غير محدد',
  };

  Future<void> _openProfile(String value) async {
    final uri = Uri.tryParse(value);
    if (uri != null && {'https', 'http'}.contains(uri.scheme)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _addMetric(Map<String, dynamic> account) async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted || !policy.allows(CodexPermission.manageSocial)) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _AccountMetricDialog(),
    );
    if (values == null || !mounted) return;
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تم حفظ القياس وتحديث لوحة الأداء.'))));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر حفظ القياس. تحقق من البيانات والصلاحيات وحاول مرة أخرى.'))));
    }
  }

  Future<void> _connectAccount() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted || !policy.allows(CodexPermission.manageSocial)) return;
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
          SnackBar(content: Text(codexText(context, 'تعذر ربط الحساب. تحقق من بيانات الربط والصلاحيات.'))),
        );
      }
    }
  }

  Future<void> _syncAccount() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted || !policy.allows(CodexPermission.manageSocial)) return;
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
          SnackBar(content: Text(codexText(context, 'تعذرت مزامنة الحساب. تحقق من الاتصال وإعدادات الربط.'))),
        );
      }
    }
  }

  Future<void> _deactivate() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!mounted || !policy.allows(CodexPermission.manageSocial)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'إيقاف الحساب؟')),
        content: Text(codexText(context, 'سيختفي الحساب من القائمة النشطة، ولن تُحذف قياساته أو منشوراته السابقة.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(codexText(context, 'إيقاف الحساب'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.from('social_accounts').update({'is_active': false, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', widget.accountId);
      if (mounted) context.pop();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر إيقاف الحساب. تحقق من الصلاحيات وحالة الربط.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).maybeWhen(
      data: (policy) => policy.allows(CodexPermission.manageSocial),
      orElse: () => false,
    );
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'لوحة أداء الصفحة')),
          actions: [IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh_rounded))],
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
                Text(codexText(context, 'تعذر تحميل بيانات لوحة الصفحة. تحقق من اتصال الإنترنت وحاول مرة أخرى.'), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: Text(codexText(context, 'إعادة المحاولة'))),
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
                _SocialAccountHero(
                  account: account,
                  latest: latest,
                  canManage: canManage,
                  onOpenProfile: account['profile_url'] is String && (account['profile_url'] as String).isNotEmpty
                      ? () => _openProfile(account['profile_url'] as String)
                      : null,
                  onSync: _syncAccount,
                  onConnect: _connectAccount,
                  onDeactivate: _deactivate,
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: Text(codexText(context, 'الأداء المسجل'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
                  if (canManage) FilledButton.tonalIcon(onPressed: () => _addMetric(account), icon: const Icon(Icons.add_chart_rounded), label: Text(codexText(context, 'إضافة قياس'))),
                ]),
                const SizedBox(height: 10),
                if (latest == null)
                  Card(child: Padding(padding: EdgeInsets.all(18), child: Text(codexText(context, 'لا توجد قياسات بعد. أضف أول قياس لبدء متابعة الأداء.'))))
                else
                  LayoutBuilder(builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 700 ? 4 : 2;
                    final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
                    return Wrap(spacing: 10, runSpacing: 10, children: [
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'المتابعون'), value: _number(_value(latest, 'followers')), icon: Icons.people_alt_outlined, color: const Color(0xFF2563EB))),
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'الوصول'), value: _number(reach), icon: Icons.visibility_outlined, color: const Color(0xFF0D9488))),
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'التفاعلات'), value: _number(engagement), icon: Icons.favorite_border_rounded, color: const Color(0xFFDB2777))),
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'معدل التفاعل'), value: '${engagementRate.toStringAsFixed(2)}%', icon: Icons.trending_up_rounded, color: const Color(0xFF7C3AED))),
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'مرات الظهور'), value: _number(_value(latest, 'impressions')), icon: Icons.bar_chart_rounded, color: const Color(0xFFD97706))),
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'زيارات الصفحة'), value: _number(_value(latest, 'profile_visits')), icon: Icons.person_search_outlined, color: const Color(0xFF0891B2))),
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'عملاء محتملون'), value: _number(_value(latest, 'leads_generated')), icon: Icons.group_add_outlined, color: const Color(0xFF4F46E5))),
                      SizedBox(width: width, child: _AnimatedMetric(title: codexText(context, 'تغير المتابعين'), value: '${followerChange >= 0 ? '+' : ''}${_number(followerChange.abs())}', icon: Icons.show_chart_rounded, color: followerChange >= 0 ? Colors.green : Colors.red)),
                    ]);
                  }),
                const SizedBox(height: 18),
                Text(codexText(context, 'إدارة المحتوى المرتبط'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                if (posts.isEmpty)
                  Card(child: Padding(padding: EdgeInsets.all(16), child: Text(codexText(context, 'لا توجد منشورات مرتبطة بهذه الصفحة حتى الآن. يمكنك إضافتها من تبويب المحتوى.'))))
                else
                  for (final post in posts.take(12))
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Icon(post['status'] == 'published' ? Icons.check_rounded : Icons.edit_calendar_outlined)),
                        title: Text(post['title'] as String? ?? codexText(context, 'محتوى بدون عنوان'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${post['content_type'] ?? 'محتوى'} • ${codexText(context, _status(post['status'] as String?))}\n${post['scheduled_at'] ?? post['published_at'] ?? 'بدون موعد مسجل'}'),
                        isThreeLine: true,
                      ),
                    ),
                const SizedBox(height: 18),
                Text(codexText(context, 'سجل القياسات'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                if (data.metrics.isEmpty)
                  Text(codexText(context, 'سيظهر سجل القياسات هنا بعد تسجيل البيانات.'))
                else
                  for (final metric in data.metrics)
                    Card(child: ListTile(
                      leading: const Icon(Icons.insights_outlined),
                      title: Text('${metric['metric_date']}  •  ${_number(_value(metric, 'followers'))} ${codexText(context, 'متابع')}'),
                      subtitle: Text('${codexText(context, 'الوصول')}: ${_number(_value(metric, 'reach'))}  •  ${codexText(context, 'التفاعلات')}: ${_number(_value(metric, 'engagements'))}  •  ${metric['source'] == 'manual' ? codexText(context, 'إدخال يدوي') : codexText(context, 'مصدر متصل')}'),
                    )),
              ],
            );
          },
        ),
      ),
    );
  }

}

class _AccountDashboardData {
  const _AccountDashboardData(this.account, this.metrics, this.posts);
  final Map<String, dynamic> account;
  final List<Map<String, dynamic>> metrics;
  final List<Map<String, dynamic>> posts;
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
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'تسجيل قياس أداء')),
      content: SizedBox(width: (MediaQuery.sizeOf(context).width - 64).clamp(0.0, 440.0).toDouble(), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(contentPadding: EdgeInsets.zero, title: Text(codexText(context, 'تاريخ القياس')), subtitle: Text('${_date.day}/${_date.month}/${_date.year}'), trailing: TextButton(
          onPressed: () async {
            final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)));
            if (picked != null) setState(() => _date = picked);
          },
          child: Text(codexText(context, 'تغيير')),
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
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed: () {
          final controllers = [_followers, _reach, _impressions, _visits, _engagements, _posts, _leads];
          if (controllers.any((c) => c.text.trim().isNotEmpty && (int.tryParse(c.text.trim()) == null || int.parse(c.text.trim()) < 0))) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'اكتب أرقامًا صحيحة غير سالبة.'))));
            return;
          }
          Navigator.pop(context, {
            'metric_date': _date.toIso8601String().substring(0, 10),
            'followers': _value(_followers), 'reach': _value(_reach),
            'impressions': _value(_impressions), 'profile_visits': _value(_visits),
            'engagements': _value(_engagements), 'posts_published': _value(_posts),
            'leads_generated': _value(_leads),
          });
        }, child: Text(codexText(context, 'حفظ القياس'))),
      ],
    ),
  );
}


class _SocialAccountHero extends StatelessWidget {
  const _SocialAccountHero({
    required this.account,
    required this.latest,
    required this.canManage,
    required this.onOpenProfile,
    required this.onSync,
    required this.onConnect,
    required this.onDeactivate,
  });

  final Map<String, dynamic> account;
  final Map<String, dynamic>? latest;
  final bool canManage;
  final VoidCallback? onOpenProfile;
  final VoidCallback onSync;
  final VoidCallback onConnect;
  final VoidCallback onDeactivate;

  @override
  Widget build(BuildContext context) {
    final platform = account['platform'] as String?;
    final connected = account['connection_status'] == 'oauth_connected';
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: .14), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(end: -36, top: -48, child: Icon(_platformIcon(platform), size: 190, color: Colors.white.withValues(alpha: .055))),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.white.withValues(alpha: .14),
                    child: Icon(_platformIcon(platform), color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('CODEX SOCIAL ACCOUNT', style: TextStyle(color: Color(0xFFBFD4FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
                    const SizedBox(height: 5),
                    Text(account['display_name'] as String? ?? codexText(context, 'حساب سوشيال'), style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                    Text('${_platform(platform)} • ${account['handle'] ?? codexText(context, 'اسم المستخدم غير معروف')}', style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 11)),
                  ])),
                  IconButton(
                    tooltip: codexText(context, 'فتح الصفحة الأصلية'),
                    onPressed: onOpenProfile,
                    icon: const Icon(Icons.open_in_new_rounded, color: Colors.white),
                  ),
                ]),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _AccountHeroTag(label: codexText(context, _connectionLabel(account['connection_status'] as String?)), icon: connected ? Icons.link_rounded : Icons.link_off_rounded),
                  _AccountHeroTag(label: latest == null ? 'لا توجد قياسات' : 'آخر قياس: ${latest?['metric_date']}', icon: Icons.insights_outlined),
                ]),
                const SizedBox(height: 11),
                Text(codexText(context, 'اسم الحساب المستخرج من الرابط قد يكون مبدئيًا. التحقق من الاسم والبيانات المباشرة يحتاج ربطًا رسميًا من المنصة.'), style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, height: 1.5)),
                if (canManage) ...[
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (['facebook', 'instagram', 'tiktok'].contains(platform)) ...[
                      if (connected)
                        FilledButton.icon(
                          onPressed: onSync,
                          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF173B86)),
                          icon: const Icon(Icons.sync_rounded),
                          label: Text(codexText(context, 'مزامنة الآن')),
                        ),
                      OutlinedButton.icon(
                        onPressed: onConnect,
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withValues(alpha: .55))),
                        icon: const Icon(Icons.link_rounded),
                        label: Text(connected ? codexText(context, 'إعادة الربط') : codexText(context, 'ربط رسمي بالحساب')),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: onDeactivate,
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withValues(alpha: .35))),
                      icon: const Icon(Icons.pause_circle_outline_rounded),
                      label: Text(codexText(context, 'إيقاف الحساب')),
                    ),
                  ]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountHeroTag extends StatelessWidget {
  const _AccountHeroTag({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: .10))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: const Color(0xFFBFD4FF)),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
    ]),
  );
}
