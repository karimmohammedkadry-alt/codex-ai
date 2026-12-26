import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';


class IntegrationsPage extends ConsumerStatefulWidget {
  const IntegrationsPage({super.key});
  @override
  ConsumerState<IntegrationsPage> createState() => _IntegrationsPageState();
}

class _IntegrationsPageState extends ConsumerState<IntegrationsPage> {
  late Future<List<Map<String, dynamic>>> _future;
  List<Map<String, dynamic>>? _cachedRows;
  bool _refreshing = false;
  bool _refreshRequested = false;

  @override
  void initState() { super.initState(); _future = _loadAndCache(); }

  Future<List<Map<String, dynamic>>> _loadAndCache() async {
    final rows = await _load();
    _cachedRows = rows;
    return rows;
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError(codexText(context, 'تعذر الاتصال بالخدمة'));
    final rows = await db.from('api_integrations')
      .select('id,provider_key,display_name,connection_status,secret_reference,public_config,last_checked_at,last_error,last_response_ms,last_status_code,last_result_details,updated_at')
      .order('display_name');
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void _refresh() {
    if (_refreshing) { _refreshRequested = true; return; }
    setState(() { _refreshing = true; _future = _loadAndCache(); });
    _future.then((_) {}, onError: (Object error, StackTrace stackTrace) {
      if (mounted && _cachedRows != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحديث التكاملات. البيانات الحالية ما زالت معروضة.'))));
      }
    }).whenComplete(() {
      if (!mounted) return;
      final refreshAgain = _refreshRequested;
      _refreshRequested = false;
      setState(() => _refreshing = false);
      if (refreshAgain) _refresh();
    });
  }

  Future<void> _add() async {
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context, builder: (_) => const _IntegrationDialog(),
    );
    if (values == null || !mounted) return;
    final draft = Map<String, dynamic>.from(values);
    final secret = (draft.remove('secret_value') as String?)?.trim();
    try {
      final inserted = await db.from('api_integrations')
        .insert({...draft, 'created_by_uid': uid})
        .select('id').single();
      final integrationId = inserted['id'] as String;
      final authMode = (draft['public_config'] as Map)['auth_mode'] as String? ?? 'none';
      if (authMode != 'none' && (secret == null || secret.isEmpty)) {
        _refresh();
        _message(codexText(context, 'تم حفظ التكامل. أدخل بيانات المصادقة عند الضغط على اختبار الاتصال.'));
        return;
      }
      await _invokeCheck(integrationId, secret: secret);
      _refresh();
    } catch (e) {
      _message(codexText(context, 'تعذر حفظ التكامل أو التحقق من الاتصال. راجع الإعدادات وحاول مرة أخرى.'));
      _refresh();
    }
  }

  Future<void> _testIntegration(Map<String, dynamic> row, {bool rotateSecret = false}) async {
    final config = Map<String, dynamic>.from(row['public_config'] as Map? ?? {});
    final authMode = config['auth_mode'] as String? ?? 'none';
    String? secret;
    final secretReference = row['secret_reference'] as String?;
    final hasVaultSecret = secretReference?.startsWith('vault:') == true;
    if (rotateSecret || (authMode != 'none' && !hasVaultSecret)) {
      secret = await showDialog<String>(
        context: context, builder: (_) => const _SecretDialog(),
      );
      if (secret == null || secret.trim().isEmpty) return;
      secret = secret.trim();
    }
    await _invokeCheck(row['id'] as String, secret: secret);
    _refresh();
  }

  Future<void> _invokeCheck(String integrationId, {String? secret}) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final body = <String, dynamic>{'integration_id': integrationId};
      if (secret != null && secret.isNotEmpty) body['secret'] = secret;
      final response = await db.functions.invoke('test-api-integration', body: body);
      final data = response.data is Map ? Map<String, dynamic>.from(response.data as Map) : <String, dynamic>{};
      if (response.status < 200 || response.status >= 300) {
        throw StateError(data['message'] ?? data['error'] ?? 'HTTP ${response.status}');
      }
      if (data['connected'] == true) {
        _message(codexText(context, 'الاتصال ناجح • HTTP ${data['http_status']} • ${data['response_ms']} ms'));
      } else {
        _message(codexText(context, 'لم ينجح الاتصال: ${data['message'] ?? data['status'] ?? 'راجع إعدادات التكامل'}'));
      }
    } catch (e) {
      _message(codexText(context, 'تعذر اختبار الاتصال الآن. حاول مرة أخرى.'));
    }
  }

  Future<void> _showHistory(Map<String, dynamic> row) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final records = await db.from('api_integration_checks')
        .select('checked_at,check_mode,status,http_status,response_ms,error_message')
        .eq('integration_id', row['id'])
        .order('checked_at', ascending: false)
        .limit(10);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => Directionality(
          textDirection: Directionality.of(context),
          child: AlertDialog(
            title: Text(codexText(context, 'سجل اختبارات ${row['display_name']}')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 520 ? MediaQuery.sizeOf(context).width * .88 : 440,
              child: records.isEmpty
                ? Text(codexText(context, 'لا توجد اختبارات مسجلة.'))
                : ListView(shrinkWrap: true, children: records.map((record) => ListTile(
                    dense: true,
                    leading: Icon(record['status'] == 'connected' ? Icons.check_circle_outline : Icons.error_outline),
                    title: Text('${record['check_mode']} • ${record['status']} • HTTP ${record['http_status'] ?? '—'}'),
                    subtitle: Text('${record['checked_at']} • ${record['response_ms'] ?? '—'} ms${record['error_message'] == null ? '' : '\\n${record['error_message']}'}'),
                  )).toList()),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إغلاق')))],
          ),
        ),
      );
    } catch (e) {
      _message(codexText(context, 'تعذر تحميل سجل الاختبارات. حاول مرة أخرى.'));
    }
  }

  Future<void> _setStatus(Map<String, dynamic> row, String status) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.from('api_integrations').update({
        'connection_status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'last_error': null,
      }).eq('id', row['id']);
      _refresh();
    } catch (e) {
      _message(codexText(context, 'تعذر تحديث إعدادات التكامل. حاول مرة أخرى.'));
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  String _status(dynamic status) => switch (status) {
    'connected' => codexText(context, 'متصل بعد اختبار ناجح'),
    'pending' => codexText(context, 'قيد الإعداد'),
    'error' => codexText(context, 'فشل الاتصال'),
    'disabled' => codexText(context, 'معطل'),
    _ => codexText(context, 'غير مُهيأ'),
  };

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageIntegrations) ?? false;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'تكاملات API والخدمات')),
          actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: codexText(context, 'تحديث'))],
        ),
        floatingActionButton: canManage
          ? FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: Text(codexText(context, 'إضافة تكامل')))
          : null,
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            final rows = snap.data ?? _cachedRows;
            if (rows == null && snap.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
            if (rows == null && snap.hasError) return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.cloud_off_rounded, size: 40),
                  const SizedBox(height: 10),
                  Text(codexText(context, 'تعذر تحميل التكاملات. تحقق من الاتصال وحاول مرة أخرى.'), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                    label: Text(codexText(context, 'إعادة المحاولة')),
                  ),
                ]),
              ),
            );
            if (rows == null) return const CodexLoadingSkeleton();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_refreshing) const LinearProgressIndicator(minHeight: 2),
                _IntegrationsHero(count: rows.length),
                const SizedBox(height:12),
                Card(child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(codexText(context, 'سجل الخدمات الخارجية'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 6),
                    Text(codexText(context, 'أضف الخدمات التي يعتمد عليها فريقك، وتحقق من إعداداتها وحالة الاتصال قبل استخدامها.')),
                    const SizedBox(height: 8),
                    Text(codexText(context, 'عدد التكاملات: ${rows.length}'), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                )),
                if (rows.isEmpty) Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text(codexText(context, 'لم تتم إضافة تكاملات بعد.'))),
                ),
                for (final row in rows)
                  Card(child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.api_outlined)),
                    title: Text(row['display_name'] as String? ?? row['provider_key'], style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(
                      codexText(context, 'الحالة: ${_status(row['connection_status'])}') +
                      codexText(context, '${row['last_checked_at'] == null ? '' : '\nآخر فحص: ${row['last_checked_at']}'}'),
                    ),
                    isThreeLine: true,
                    trailing: canManage ? Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 0,
                      children: [
                        IconButton(
                          tooltip: codexText(context, 'اختبار الاتصال'),
                          onPressed: () => _testIntegration(row),
                          icon: const Icon(Icons.play_circle_outline),
                        ),
                        IconButton(
                          tooltip: codexText(context, 'سجل الاختبارات'),
                          onPressed: () => _showHistory(row),
                          icon: const Icon(Icons.history),
                        ),
                        if (((row['public_config'] as Map?)?['auth_mode'] as String? ?? 'none') != 'none')
                          IconButton(
                            tooltip: codexText(context, 'تحديث المفتاح'),
                            onPressed: () => _testIntegration(row, rotateSecret: true),
                            icon: const Icon(Icons.key_outlined),
                          ),
                        PopupMenuButton<String>(
                          onSelected: (v) => _setStatus(row, v),
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'not_configured', child: Text(codexText(context, 'غير مُهيأ'))),
                            PopupMenuItem(value: 'pending', child: Text(codexText(context, 'قيد الإعداد'))),
                            PopupMenuItem(value: 'disabled', child: Text(codexText(context, 'معطل'))),
                          ],
                        ),
                      ],
                    ) : null,
                  )),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _IntegrationDialog extends StatefulWidget {
  const _IntegrationDialog();
  @override
  State<_IntegrationDialog> createState() => _IntegrationDialogState();
}

class _IntegrationDialogState extends State<_IntegrationDialog> {
  final _key = TextEditingController();
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _header = TextEditingController(text: 'x-api-key');
  final _expected = TextEditingController();
  final _secret = TextEditingController();
  String _authMode = 'none';
  String _checkMode = 'health';

  @override
  void dispose() {
    _key.dispose(); _name.dispose(); _url.dispose(); _header.dispose(); _expected.dispose(); _secret.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'إضافة تكامل API')),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .88 : 460,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _key, decoration: InputDecoration(labelText: codexText(context, 'معرف المزود (provider_key)'))),
          const SizedBox(height: 8),
          TextField(controller: _name, decoration: InputDecoration(labelText: codexText(context, 'اسم الخدمة'))),
          const SizedBox(height: 8),
          TextField(controller: _url, decoration: InputDecoration(labelText: codexText(context, 'رابط Health Check (HTTPS)'))),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _checkMode,
            decoration: InputDecoration(labelText: codexText(context, 'نوع الاختبار')),
            items: const [
              DropdownMenuItem(value: 'health', child: Text('Health Check (HEAD/GET)')),
              DropdownMenuItem(value: 'webhook', child: Text('Webhook Test (POST)')),
            ],
            onChanged: (v) => setState(() => _checkMode = v ?? _checkMode),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _authMode,
            decoration: InputDecoration(labelText: codexText(context, 'طريقة المصادقة')),
            items: [
              DropdownMenuItem(value: 'none', child: Text(codexText(context, 'بدون مفتاح'))),
              const DropdownMenuItem(value: 'bearer', child: Text('Bearer Token')),
              const DropdownMenuItem(value: 'api_key_header', child: Text('API Key Header')),
              const DropdownMenuItem(value: 'basic', child: Text('Basic Auth (username:password)')),
            ],
            onChanged: (v) => setState(() => _authMode = v ?? _authMode),
          ),
          if (_authMode == 'api_key_header') ...[
            const SizedBox(height: 8),
            TextField(controller: _header, decoration: InputDecoration(labelText: codexText(context, 'اسم Header'))),
          ],
          const SizedBox(height: 8),
          TextField(controller: _expected, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: codexText(context, 'HTTP Status المتوقع (اختياري)'))),
          if (_authMode != 'none') ...[
            const SizedBox(height: 8),
            TextField(controller: _secret, obscureText: true, enableSuggestions: false, autocorrect: false,
              decoration: InputDecoration(labelText: codexText(context, 'مفتاح API / كلمة المرور'), helperText: codexText(context, 'يُرسل مباشرة إلى الخادم ليُحفظ في Vault؛ لا يُحفظ داخل جدول التكاملات.'))),
          ],
        ])),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed: () {
          final key = _key.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
          final uri = Uri.tryParse(_url.text.trim());
          final expected = int.tryParse(_expected.text.trim());
          if (key.isEmpty || _name.text.trim().length < 2 || uri == null || uri.scheme != 'https') return;
          if (_expected.text.trim().isNotEmpty && (expected == null || expected < 100 || expected > 599)) return;
          if (_authMode != 'none' && _secret.text.trim().isEmpty) return;
          Navigator.pop(context, {
            'provider_key': key,
            'display_name': _name.text.trim(),
            'connection_status': 'pending',
            'secret_reference': null,
            'public_config': {
              'health_url': _url.text.trim(),
              'auth_mode': _authMode,
              'check_mode': _checkMode,
              'header_name': _header.text.trim().isEmpty ? 'x-api-key' : _header.text.trim(),
              'expected_status': expected,
            },
            'secret_value': _secret.text,
          });
        }, child: Text(codexText(context, 'حفظ واختبار'))),
      ],
    ),
  );
}

class _SecretDialog extends StatefulWidget {
  const _SecretDialog();
  @override
  State<_SecretDialog> createState() => _SecretDialogState();
}
class _SecretDialogState extends State<_SecretDialog> {
  final _secret = TextEditingController();
  @override
  void dispose() { _secret.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'إدخال بيانات المصادقة')),
      content: TextField(controller: _secret, obscureText: true, enableSuggestions: false, autocorrect: false,
        decoration: InputDecoration(labelText: codexText(context, 'مفتاح API أو بيانات Basic Auth'))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed: () => Navigator.pop(context, _secret.text), child: Text(codexText(context, 'حفظ واختبار'))),
      ],
    ),
  );
}


class _IntegrationsHero extends StatelessWidget {
  const _IntegrationsHero({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Container(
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
        PositionedDirectional(
          end: -34,
          top: -50,
          child: Icon(Icons.hub_rounded, size: 190, color: Colors.white.withValues(alpha: .055)),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .13), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withValues(alpha: .14))),
                child: const Icon(Icons.hub_outlined, color: Colors.white, size: 25),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('CODEX INTEGRATION CONTROL', style: TextStyle(color: Color(0xFFBFD4FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
                    const SizedBox(height: 7),
                    Text(codexText(context, 'تكاملات API والخدمات'), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    Text(codexText(context, 'إدارة الخدمات المتصلة ومراجعة إعداداتها وحالة الاتصال بها.'), style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
                      child: Text(codexText(context, 'عدد التكاملات: $count'), style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
