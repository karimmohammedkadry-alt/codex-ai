import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import 'social_content_page.dart';
import 'social_campaigns_page.dart';
import 'social_analytics_page.dart';

class SocialHubPage extends ConsumerStatefulWidget {
  const SocialHubPage({super.key});
  @override
  ConsumerState<SocialHubPage> createState() => _SocialHubPageState();
}

class _SocialHubPageState extends ConsumerState<SocialHubPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final rows = await db.from('social_accounts').select().eq('is_active', true).order('platform');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
  }

  Future<void> _add() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _SocialAccountDialog(),
    );
    if (data == null) return;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    try {
      await db.from('social_accounts').insert({...data, 'created_by_uid': uid});
      if (mounted) await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر حفظ الحساب: $error')),
        );
      }
    }
  }

  Future<void> _open(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !{'https', 'http'}.contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _addMetric(Map<String, dynamic> account) async {
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _SocialMetricDialog(),
    );
    if (values == null || !mounted) return;
    try {
      await db.from('social_account_metrics').insert({
        ...values,
        'social_account_id': account['id'],
        'recorded_by_uid': uid,
        'source': 'manual',
      });
      if (mounted) {
        await _refresh();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ مؤشرات الحساب.')));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ المؤشرات: $error')));
    }
  }

  Future<void> _showMetrics(Map<String, dynamic> account) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    final rows = await db
        .from('social_account_metrics')
        .select()
        .eq('social_account_id', account['id'])
        .order('metric_date', ascending: false)
        .limit(30);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('مؤشرات ${account['display_name']}'),
        content: SizedBox(
          width: 520,
          child: rows.isEmpty
              ? const Text('لا توجد مؤشرات مسجلة لهذا الحساب حتى الآن.')
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final row in rows)
                        ListTile(
                          dense: true,
                          title: Text('التاريخ: ${row['metric_date']}'),
                          subtitle: Text(
                            'متابعون: ${row['followers']}  •  وصول: ${row['reach']}\n'
                            'ظهور: ${row['impressions']}  •  زيارات: ${row['profile_visits']}\n'
                            'تفاعل: ${row['engagements']}  •  منشورات: ${row['posts_published']}  •  Leads: ${row['leads_generated']}',
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageSocial) == true;
    final canView = policy?.allows(CodexPermission.viewSocial) == true;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Social Hub – إدارة السوشيال'),
            bottom: const TabBar(
              isScrollable: true,
              tabs: [
                Tab(icon: Icon(Icons.account_circle_outlined), text: 'الحسابات'),
                Tab(icon: Icon(Icons.calendar_month_outlined), text: 'المحتوى'),
                Tab(icon: Icon(Icons.campaign_outlined), text: 'الحملات'),
                Tab(icon: Icon(Icons.insights_outlined), text: 'التحليلات'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _accountsBody(canView, canManage),
              SocialContentPage(canView: canView, canManage: canManage),
              SocialCampaignsPage(canView: canView, canManage: canManage),
              SocialAnalyticsPage(canView: canView),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountsBody(bool canView, bool canManage) {
    if (!canView) return const Center(child: Text('ليس لديك صلاحية عرض حسابات السوشيال.'));
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Text('تعذر تحميل الحسابات: ${snapshot.error}'));
        final accounts = snapshot.data ?? [];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.campaign_outlined, size: 28),
                  const SizedBox(width: 10),
                  Expanded(child: Text('حسابات CODEX النشطة: ${accounts.length}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
                  IconButton(tooltip: 'تحديث الحسابات', onPressed: _refresh, icon: const Icon(Icons.refresh)),
                  if (canManage) FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('إضافة حساب')),
                ]),
                const SizedBox(height: 8),
                const Text('أضف رابط الصفحة فقط. يستخرج CODEX المنصة واسم المستخدم والاسم المبدئي من الرابط عند الإمكان. البيانات الحية تحتاج ربطًا رسميًا من المنصة.',
                  style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.5)),
              ]),
            )),
            if (accounts.isEmpty) const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('لا توجد حسابات مضافة. أضف رابط الصفحة لبدء المتابعة.')),
            ),
            for (final account in accounts)
              Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push('/social/accounts/${account['id']}'),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: CircleAvatar(child: Icon(_platformIcon(account['platform'] as String?))),
                    title: Text(account['display_name'] as String? ?? 'حساب سوشيال', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(
                      '${account['platform']} • ${account['handle'] ?? 'اسم المستخدم غير متاح'}\n'
                      'الحالة: ${account['connection_status'] == 'oauth_connected' ? 'ربط رسمي' : account['connection_status'] == 'needs_attention' ? 'يحتاج مراجعة' : 'رابط فقط / غير متصل'}',
                    ),
                    isThreeLine: false,
                    trailing: PopupMenuButton<String>(
                      tooltip: 'إجراءات الصفحة',
                      onSelected: (action) {
                        if (action == 'metrics') _showMetrics(account);
                        if (action == 'add_metric' && canManage) _addMetric(account);
                        if (action == 'open') _open(account['profile_url'] as String);
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'metrics', child: Text('عرض القياسات')),
                        if (canManage) const PopupMenuItem(value: 'add_metric', child: Text('إضافة قياس')),
                        const PopupMenuItem(value: 'open', child: Text('فتح الصفحة الأصلية')),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }

  IconData _platformIcon(String? platform) {
    switch (platform) {
      case 'facebook': return Icons.facebook;
      case 'instagram': return Icons.camera_alt_outlined;
      case 'tiktok': return Icons.music_note;
      case 'youtube': return Icons.play_circle_outline;
      case 'linkedin': return Icons.work_outline;
      default: return Icons.public;
    }
  }
}

class _SocialAccountDialog extends StatefulWidget {
  const _SocialAccountDialog();
  @override
  State<_SocialAccountDialog> createState() => _SocialAccountDialogState();
}

class _SocialAccountDialogState extends State<_SocialAccountDialog> {
  final _url = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  _ParsedSocialProfile? _parse(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return null;
    if (!value.contains('://')) value = 'https://$value';
    final uri = Uri.tryParse(value);
    if (uri == null || !{'https', 'http'}.contains(uri.scheme) || uri.host.isEmpty) return null;
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    String platform = 'other';
    if (host == 'facebook.com' || host == 'fb.com' || host.endsWith('.facebook.com')) platform = 'facebook';
    else if (host == 'instagram.com' || host.endsWith('.instagram.com')) platform = 'instagram';
    else if (host == 'tiktok.com' || host.endsWith('.tiktok.com')) platform = 'tiktok';
    else if (host == 'linkedin.com' || host.endsWith('.linkedin.com')) platform = 'linkedin';
    else if (host == 'youtube.com' || host == 'youtu.be' || host.endsWith('.youtube.com')) platform = 'youtube';

    final segments = uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    String? handle;
    if (platform == 'facebook') {
      if (segments.isNotEmpty && segments.first.toLowerCase() == 'pages' && segments.length > 1) {
        handle = segments[1];
      } else if (segments.isNotEmpty && segments.first.toLowerCase() != 'profile.php') {
        handle = segments.first;
      } else {
        handle = uri.queryParameters['id'];
      }
    } else if (platform == 'instagram') {
      if (segments.isNotEmpty && !{'p','reel','reels','stories','explore','accounts'}.contains(segments.first.toLowerCase())) handle = segments.first;
    } else if (platform == 'tiktok') {
      if (segments.isNotEmpty) handle = segments.first.startsWith('@') ? segments.first : null;
    } else if (platform == 'linkedin') {
      if (segments.length > 1 && {'company','in','school','showcase'}.contains(segments.first.toLowerCase())) handle = segments[1];
    } else if (platform == 'youtube') {
      if (segments.isNotEmpty && segments.first.startsWith('@')) handle = segments.first;
      else if (segments.length > 1 && {'channel','c','user'}.contains(segments.first.toLowerCase())) handle = segments[1];
    } else if (segments.isNotEmpty) {
      handle = segments.first;
    }

    final cleanHandle = handle?.replaceFirst(RegExp(r'^@'), '');
    final label = cleanHandle == null || cleanHandle.isEmpty
        ? '${_platformLabel(platform)} – صفحة'
        : cleanHandle.replaceAll(RegExp(r'[-_.]+'), ' ');
    final normalized = uri.replace(scheme: 'https').toString();
    return _ParsedSocialProfile(platform: platform, handle: cleanHandle, displayName: label, url: normalized);
  }

  static String _platformLabel(String value) => switch (value) {
    'facebook' => 'Facebook', 'instagram' => 'Instagram', 'tiktok' => 'TikTok',
    'linkedin' => 'LinkedIn', 'youtube' => 'YouTube', _ => 'Social',
  };

  @override
  Widget build(BuildContext context) {
    final parsed = _parse(_url.text);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('إضافة صفحة سوشيال'),
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'رابط الصفحة',
                hintText: 'https://instagram.com/yourpage',
                prefixIcon: const Icon(Icons.link_rounded),
                border: const OutlineInputBorder(),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            if (parsed != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('المنصة المكتشفة: ${_platformLabel(parsed.platform)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('الاسم المبدئي: ${parsed.displayName}', style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
            const SizedBox(height: 10),
            const Text('سيُحفظ الرابط والبيانات المستخرجة منه فقط. لا يتم تسجيل الدخول إلى حسابك أو جلب أرقام المتابعين تلقائيًا دون ربط رسمي OAuth.',
              style: TextStyle(color: Colors.grey, fontSize: 11, height: 1.5)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final value = _parse(_url.text);
              if (value == null) {
                setState(() => _error = 'أدخل رابط صفحة صحيحًا يبدأ بـ https:// أو اسم نطاق معروف.');
                return;
              }
              Navigator.pop(context, {
                'platform': value.platform,
                'display_name': value.displayName,
                'handle': value.handle,
                'profile_url': value.url,
                'connection_status': 'link_only',
              });
            },
            child: const Text('إضافة الصفحة'),
          ),
        ],
      ),
    );
  }
}

class _ParsedSocialProfile {
  const _ParsedSocialProfile({required this.platform, required this.handle, required this.displayName, required this.url});
  final String platform;
  final String? handle;
  final String displayName;
  final String url;
}

class _SocialMetricDialog extends StatefulWidget {
  const _SocialMetricDialog();
  @override
  State<_SocialMetricDialog> createState() => _SocialMetricDialogState();
}
class _SocialMetricDialogState extends State<_SocialMetricDialog> {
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
    _followers.dispose(); _reach.dispose(); _impressions.dispose();
    _visits.dispose(); _engagements.dispose(); _posts.dispose(); _leads.dispose();
    super.dispose();
  }
  int _number(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;
  Widget _field(TextEditingController c, String label) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())),
  );
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: AlertDialog(
      title: const Text('إضافة مؤشرات الحساب'),
      content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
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
        _field(_visits, 'زيارات الملف الشخصي'),
        _field(_engagements, 'التفاعلات'),
        _field(_posts, 'المنشورات المنشورة'),
        _field(_leads, 'العملاء المحتملون'),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () {
          final values = [_followers,_reach,_impressions,_visits,_engagements,_posts,_leads];
          if (values.any((v) => v.text.trim().isNotEmpty && (int.tryParse(v.text.trim()) == null || int.parse(v.text.trim()) < 0))) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب أرقامًا صحيحة غير سالبة.')));
            return;
          }
          Navigator.pop(context, {
            'metric_date': _date.toIso8601String().substring(0,10),
            'followers': _number(_followers), 'reach': _number(_reach),
            'impressions': _number(_impressions), 'profile_visits': _number(_visits),
            'engagements': _number(_engagements), 'posts_published': _number(_posts),
            'leads_generated': _number(_leads),
          });
        }, child: const Text('حفظ المؤشرات')),
      ],
    ),
  );
}
