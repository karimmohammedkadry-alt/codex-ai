import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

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
                            'تفاعل: ${row['engagements']}  •  منشورات: ${row['posts_published']}',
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
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Social Hub – إدارة السوشيال'),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                onPressed: _add,
                icon: const Icon(Icons.add),
                label: const Text('إضافة حساب'),
              )
            : null,
        body: !canView
            ? const Center(child: Text('ليس لديك صلاحية عرض حسابات السوشيال.'))
            : FutureBuilder<List<Map<String, dynamic>>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('تعذر تحميل الحسابات: ${snapshot.error}'));
                  }
                  final accounts = snapshot.data ?? [];
                  if (accounts.isEmpty) {
                    return const Center(
                      child: Text('لا توجد حسابات مضافة. أضف حسابات CODEX لبدء إدارتها.'),
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              const Icon(Icons.campaign_outlined, size: 30),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'حسابات CODEX النشطة: ${accounts.length}',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final account in accounts)
                        Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            leading: CircleAvatar(
                              child: Icon(_platformIcon(account['platform'] as String?)),
                            ),
                            title: Text(
                              account['display_name'] as String? ?? 'حساب سوشيال',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            subtitle: Text(
                              '${account['platform']} • ${account['handle'] ?? ''}\n'
                              '${account['contact_email'] ?? 'لا يوجد بريد مسجل'}',
                            ),
                            isThreeLine: true,
                            trailing: Wrap(
                              spacing: 0,
                              children: [
                                if (canManage)
                                  IconButton(
                                    tooltip: 'إضافة مؤشرات',
                                    onPressed: () => _addMetric(account),
                                    icon: const Icon(Icons.add_chart_outlined),
                                  ),
                                IconButton(
                                  tooltip: 'المؤشرات',
                                  onPressed: () => _showMetrics(account),
                                  icon: const Icon(Icons.insights_outlined),
                                ),
                                IconButton(
                                  tooltip: 'فتح الصفحة',
                                  onPressed: () => _open(account['profile_url'] as String),
                                  icon: const Icon(Icons.open_in_new),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 80),
                    ],
                  );
                },
              ),
      ),
    );
  }

  IconData _platformIcon(String? platform) {
    switch (platform) {
      case 'facebook':
        return Icons.facebook;
      case 'instagram':
        return Icons.camera_alt_outlined;
      case 'tiktok':
        return Icons.music_note;
      case 'youtube':
        return Icons.play_circle_outline;
      case 'linkedin':
        return Icons.work_outline;
      default:
        return Icons.public;
    }
  }
}

class _SocialAccountDialog extends StatefulWidget {
  const _SocialAccountDialog();

  @override
  State<_SocialAccountDialog> createState() => _SocialAccountDialogState();
}

class _SocialAccountDialogState extends State<_SocialAccountDialog> {
  final _name = TextEditingController();
  final _handle = TextEditingController();
  final _url = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  String _platform = 'facebook';

  @override
  void dispose() {
    _name.dispose();
    _handle.dispose();
    _url.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController controller, String label, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('إضافة حساب سوشيال'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _platform,
                  decoration: const InputDecoration(
                    labelText: 'المنصة',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'facebook', child: Text('Facebook')),
                    DropdownMenuItem(value: 'instagram', child: Text('Instagram')),
                    DropdownMenuItem(value: 'tiktok', child: Text('TikTok')),
                    DropdownMenuItem(value: 'linkedin', child: Text('LinkedIn')),
                    DropdownMenuItem(value: 'youtube', child: Text('YouTube')),
                    DropdownMenuItem(value: 'other', child: Text('أخرى')),
                  ],
                  onChanged: (value) => setState(() => _platform = value ?? 'facebook'),
                ),
                _field(_name, 'اسم الصفحة / الحساب', required: true),
                _field(_handle, 'اسم المستخدم'),
                _field(_url, 'رابط الصفحة', required: true),
                _field(_email, 'البريد الإلكتروني (اختياري)'),
                _field(_phone, 'رقم الهاتف (اختياري)'),
                const SizedBox(height: 12),
                const Text(
                  'لأمان الحسابات، لا تحفظ كلمات المرور داخل CODEX. استخدم تسجيل الدخول الرسمي أو OAuth عند توفره.',
                  style: TextStyle(color: Colors.deepOrange, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final uri = Uri.tryParse(_url.text.trim());
              if (_name.text.trim().isEmpty ||
                  uri == null ||
                  !{'https', 'http'}.contains(uri.scheme)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('أدخل اسم الحساب ورابطًا صحيحًا.')),
                );
                return;
              }
              Navigator.pop(context, {
                'platform': _platform,
                'display_name': _name.text.trim(),
                'handle': _handle.text.trim().isEmpty ? null : _handle.text.trim(),
                'profile_url': _url.text.trim(),
                'contact_email': _email.text.trim().isEmpty ? null : _email.text.trim(),
                'contact_phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
              });
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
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
          if (values.any((v) => v.text.trim().isNotEmpty && (int.tryParse(v.text.trim()) == null || int.parse(v.text.trim()) < 0))) return;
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

