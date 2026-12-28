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

  @override
  void initState() { super.initState(); _future = _load(); }

  Future<List<Map<String, dynamic>>> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError(codexText(context, 'تعذر الاتصال بالخدمة'));
    final rows = await db.from('api_integrations')
      .select('id,provider_key,display_name,connection_status,secret_reference,public_config,last_checked_at,last_error,last_response_ms,last_status_code,last_result_details,updated_at')
      .order('display_name');
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<void> _add() async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.role != CodexRole.owner ||
        policy?.allows(CodexPermission.manageIntegrations) != true) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context, builder: (_) => const _IntegrationDialog(),
    );
    if (values == null || !mounted) return;
    final draft = Map<String, dynamic>.from(values);
    final secret = (draft.remove('secret_value') as String?)?.trim();
    String integrationId;
    try {
      final inserted = await db.from('api_integrations')
        .insert({...draft, 'created_by_uid': uid})
        .select('id').single();
      integrationId = inserted['id'] as String;
    } catch (e) {
      if (!mounted) return;
      _message(codexText(context, 'لم يتم حفظ التكامل. تحقق من البيانات والصلاحيات ثم حاول مرة أخرى.'));
      return;
    }
    final authMode = (draft['public_config'] as Map)['auth_mode'] as String? ?? 'none';
    if (authMode != 'none' && secret != null && secret.isNotEmpty) {
      try {
        final response = await db.functions.invoke(
          'test-api-integration',
          body: {
            'integration_id': integrationId,
            'secret': secret,
            'store_secret_only': true,
          },
        );
        final data = response.data is Map
            ? Map<String, dynamic>.from(response.data as Map)
            : <String, dynamic>{};
        if (response.status < 200 || response.status >= 300 || data['secret_saved'] != true) {
          throw StateError(data['message'] ?? data['error'] ?? 'Credential storage failed');
        }
      } catch (e) {
        if (!mounted) return;
        _refresh();
        _message(codexText(context, 'تم حفظ التكامل، لكن تعذر حفظ مفتاح المصادقة في المخزن الآمن. استخدم زر تحديث المفتاح لإعادة المحاولة.'));
        return;
      }
    }
    if (!mounted) return;
    _refresh();
    _message(codexText(context, 'تم حفظ التكامل بنجاح. لم يتم إجراء أي اختبار اتصال. يمكنك الاختبار يدويًا في أي وقت.'));
  }

  Future<void> _editIntegration(Map<String, dynamic> row) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.role != CodexRole.owner ||
        policy?.allows(CodexPermission.manageIntegrations) != true) return;
    final config = Map<String, dynamic>.from(row['public_config'] as Map? ?? {});
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _EditIntegrationDialog(row: row, config: config),
    );
    if (values == null || !mounted) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final response = await db.functions.invoke(
        'update-api-integration',
        body: {
          'integration_id': row['id'],
          'display_name': values['display_name'],
          'health_url': values['health_url'],
          'auth_mode': values['auth_mode'],
          'check_mode': values['check_mode'],
          'header_name': values['header_name'],
          'expected_status': values['expected_status'],
        },
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      if (response.status < 200 || response.status >= 300 || data['success'] != true) {
        throw StateError(data['error'] ?? 'HTTP ${response.status}');
      }
      _refresh();
      final rotateRequired = data['credentials_must_be_rotated'] == true;
      _message(codexText(context, rotateRequired
          ? 'تم تحديث الإعدادات. أدخل مفتاحًا جديدًا من زر تحديث المفتاح قبل اختبار الاتصال.'
          : 'تم تحديث إعدادات التكامل. أعد اختبار الاتصال للتأكد من الإعدادات الجديدة.'));
    } catch (e) {
      if (!mounted) return;
      _message(codexText(context, 'تعذر تحديث التكامل: ${e.toString().replaceFirst('Exception: ', '')}'));
    }
  }

  Future<void> _testIntegration(Map<String, dynamic> row, {bool rotateSecret = false}) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.testIntegrations) != true) return;
    final config = Map<String, dynamic>.from(row['public_config'] as Map? ?? {});
    final authMode = config['auth_mode'] as String? ?? 'none';
    String? secret;
    final secretReference = row['secret_reference'] as String?;
    final hasVaultSecret = secretReference?.startsWith('vault:') == true;
    if (rotateSecret ||
        (authMode != 'none' && (!hasVaultSecret || config['credentials_required'] == true))) {
      secret = await showDialog<String>(
        context: context, builder: (_) => const _SecretDialog(),
      );
      if (secret == null || secret.trim().isEmpty || !mounted) return;
      secret = secret.trim();
    }
    if (!mounted) return;
    await _invokeCheck(row['id'] as String, secret: secret);
    _refresh();
  }

  Future<bool> _invokeCheck(String integrationId, {String? secret, bool showMessage = true}) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return false;
    try {
      final body = <String, dynamic>{'integration_id': integrationId};
      if (secret != null && secret.isNotEmpty) body['secret'] = secret;
      final response = await db.functions.invoke('test-api-integration', body: body);
      if (!mounted) return false;
      final data = response.data is Map ? Map<String, dynamic>.from(response.data as Map) : <String, dynamic>{};
      if (response.status < 200 || response.status >= 300) {
        throw StateError(data['message'] ?? data['error'] ?? 'HTTP ${response.status}');
      }
      if (data['connected'] == true) {
        if (showMessage) _message(codexText(context, 'الاتصال ناجح • HTTP ${data['http_status']} • ${data['response_ms']} ms'));
        return true;
      }
      if (showMessage) _message(codexText(context, 'لم ينجح الاتصال: ${data['message'] ?? data['status'] ?? 'راجع إعدادات التكامل'}'));
      return false;
    } catch (e) {
      if (showMessage) _message(codexText(context, 'تعذر اختبار الاتصال: ${e.toString().replaceFirst('Exception: ', '')}'));
      return false;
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
      if (!mounted) return;
      _message(codexText(context, 'تعذر تحميل سجل الاختبارات. حاول مرة أخرى.'));
    }
  }

  Future<void> _deleteIntegration(Map<String, dynamic> row) async {
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.role != CodexRole.owner ||
        policy?.allows(CodexPermission.manageIntegrations) != true) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteIntegrationDialog(
        displayName: row['display_name'] as String? ?? row['provider_key'] as String? ?? '',
      ),
    );
    if (confirmed != true || !mounted) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final deleted = await db.from('api_integrations')
          .delete()
          .eq('id', row['id'])
          .select('id')
          .maybeSingle();
      if (deleted == null) {
        throw StateError('Integration was not deleted; it may no longer exist or access was denied.');
      }
      _refresh();
      _message(codexText(context, 'تم حذف التكامل وسجل اختباراته المرتبط.'));
    } catch (e) {
      if (!mounted) return;
      _message(codexText(context, 'تعذر حذف التكامل. تحقق من الصلاحيات وحاول مرة أخرى.'));
    }
  }

  Future<void> _setStatus(Map<String, dynamic> row, String status) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final updated = await db.from('api_integrations').update({
        'connection_status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        'last_error': null,
      }).eq('id', row['id']).select('id').maybeSingle();
      if (updated == null) {
        throw StateError('Integration was not updated; it may no longer exist or access was denied.');
      }
      _refresh();
    } catch (e) {
      if (!mounted) return;
      _message(codexText(context, 'تعذر تحديث إعدادات التكامل. حاول مرة أخرى.'));
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  String _lastCheckSummary(Map<String, dynamic> row) {
    final parts = <String>[
      codexText(context, 'الحالة: ${_status(row['connection_status'])}'),
    ];
    if (row['last_checked_at'] != null) {
      parts.add(codexText(context, 'آخر فحص: ${row['last_checked_at']}'));
    }
    if (row['last_status_code'] != null) {
      parts.add('HTTP ${row['last_status_code']}');
    }
    if (row['last_response_ms'] != null) {
      parts.add('${row['last_response_ms']} ms');
    }
    final error = row['last_error'] as String?;
    if (error != null && error.trim().isNotEmpty) {
      parts.add(codexText(context, 'سبب آخر فشل: ${error.trim()}'));
    }
    return parts.join(' • ');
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
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageIntegrations) ?? false;
    final canTest = policy?.allows(CodexPermission.testIntegrations) ?? false;
    final canView = policy?.allows(CodexPermission.viewIntegrations) ?? false;
    final canAdd = policy?.role == CodexRole.owner && canManage;
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'تكاملات API والخدمات')),
          actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: codexText(context, 'تحديث'))],
        ),
        floatingActionButton: canAdd
          ? FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: Text(codexText(context, 'إضافة تكامل')))
          : null,
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const CodexLoadingSkeleton();
            if (snap.hasError) return Center(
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
            final rows = snap.data ?? [];
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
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
                    subtitle: Text(_lastCheckSummary(row)),
                    isThreeLine: true,
                    trailing: (canManage || canTest || canView) ? Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 0,
                      children: [
                        if (canAdd) IconButton(
                          tooltip: codexText(context, 'تعديل الإعدادات'),
                          onPressed: () => _editIntegration(row),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        if (canTest) IconButton(
                          tooltip: codexText(context, 'اختبار الاتصال'),
                          onPressed: () => _testIntegration(row),
                          icon: const Icon(Icons.play_circle_outline),
                        ),
                        if (canView) IconButton(
                          tooltip: codexText(context, 'سجل الاختبارات'),
                          onPressed: () => _showHistory(row),
                          icon: const Icon(Icons.history),
                        ),
                        if (canTest && ((row['public_config'] as Map?)?['auth_mode'] as String? ?? 'none') != 'none')
                          IconButton(
                            tooltip: codexText(context, 'تحديث المفتاح'),
                            onPressed: () => _testIntegration(row, rotateSecret: true),
                            icon: const Icon(Icons.key_outlined),
                          ),
                        if (canManage) PopupMenuButton<String>(
                          onSelected: (v) => _setStatus(row, v),
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'not_configured', child: Text(codexText(context, 'غير مُهيأ'))),
                            PopupMenuItem(value: 'pending', child: Text(codexText(context, 'قيد الإعداد'))),
                            PopupMenuItem(value: 'disabled', child: Text(codexText(context, 'معطل'))),
                          ],
                        ),
                        if (canAdd) IconButton(
                          tooltip: codexText(context, 'حذف التكامل'),
                          onPressed: () => _deleteIntegration(row),
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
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
            'public_config': {
              'health_url': _url.text.trim(),
              'auth_mode': _authMode,
              'check_mode': _checkMode,
              'header_name': _header.text.trim().isEmpty ? 'x-api-key' : _header.text.trim(),
              'expected_status': expected,
            },
            'secret_value': _secret.text,
          });
        }, child: Text(codexText(context, 'حفظ التكامل'))),
      ],
    ),
  );
}

class _DeleteIntegrationDialog extends StatefulWidget {
  const _DeleteIntegrationDialog({required this.displayName});
  final String displayName;

  @override
  State<_DeleteIntegrationDialog> createState() => _DeleteIntegrationDialogState();
}

class _DeleteIntegrationDialogState extends State<_DeleteIntegrationDialog> {
  final _confirmation = TextEditingController();

  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'تأكيد حذف التكامل')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(codexText(context,
              'الحذف نهائي: هيتم حذف التكامل وكل سجل اختبارات الاتصال المرتبط بيه. مش هتقدر تسترجع السجل من داخل النظام.')),
            const SizedBox(height: 14),
            Text(codexText(context, 'اكتب اسم التكامل للتأكيد: ${widget.displayName}')),
            const SizedBox(height: 8),
            TextField(
              controller: _confirmation,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: codexText(context, 'اسم التكامل'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(codexText(context, 'إلغاء')),
        ),
        FilledButton(
          onPressed: _confirmation.text.trim() == widget.displayName
              ? () => Navigator.pop(context, true)
              : null,
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          child: Text(codexText(context, 'حذف نهائي')),
        ),
      ],
    ),
  );
}

class _EditIntegrationDialog extends StatefulWidget {
  const _EditIntegrationDialog({required this.row, required this.config});
  final Map<String, dynamic> row;
  final Map<String, dynamic> config;

  @override
  State<_EditIntegrationDialog> createState() => _EditIntegrationDialogState();
}

class _EditIntegrationDialogState extends State<_EditIntegrationDialog> {
  late final TextEditingController _name;
  late final TextEditingController _url;
  late final TextEditingController _header;
  late final TextEditingController _expected;
  late String _authMode;
  late String _checkMode;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.row['display_name'] as String? ?? '');
    _url = TextEditingController(text: widget.config['health_url'] as String? ?? '');
    _header = TextEditingController(text: widget.config['header_name'] as String? ?? 'x-api-key');
    _expected = TextEditingController(text: widget.config['expected_status']?.toString() ?? '');
    _authMode = widget.config['auth_mode'] as String? ?? 'none';
    _checkMode = widget.config['check_mode'] as String? ?? 'health';
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _header.dispose();
    _expected.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, 'تعديل إعدادات التكامل')),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 540
            ? MediaQuery.sizeOf(context).width * .88 : 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _name,
              maxLength: 100,
              decoration: InputDecoration(labelText: codexText(context, 'اسم الخدمة')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: codexText(context, 'رابط Health Check (HTTPS)')),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _checkMode,
              decoration: InputDecoration(labelText: codexText(context, 'نوع الاختبار')),
              items: const [
                DropdownMenuItem(value: 'health', child: Text('Health Check (HEAD/GET)')),
                DropdownMenuItem(value: 'webhook', child: Text('Webhook Test (POST)')),
              ],
              onChanged: (value) => setState(() => _checkMode = value ?? _checkMode),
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
              onChanged: (value) => setState(() => _authMode = value ?? _authMode),
            ),
            if (_authMode == 'api_key_header') ...[
              const SizedBox(height: 8),
              TextField(controller: _header,
                decoration: InputDecoration(labelText: codexText(context, 'اسم Header'))),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _expected,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: codexText(context, 'HTTP Status المتوقع (اختياري)')),
            ),
            const SizedBox(height: 8),
            Text(
              codexText(context, 'المفتاح السري الحالي يظل محفوظًا في Vault ولا يظهر هنا. لتغييره استخدم زر تحديث المفتاح بعد حفظ الإعدادات.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context),
          child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: () {
            final uri = Uri.tryParse(_url.text.trim());
            final expected = int.tryParse(_expected.text.trim());
            if (_name.text.trim().length < 2 || uri == null || uri.scheme != 'https') return;
            if (_expected.text.trim().isNotEmpty &&
                (expected == null || expected < 100 || expected > 599)) return;
            Navigator.pop(context, {
              'display_name': _name.text.trim(),
              'health_url': _url.text.trim(),
              'auth_mode': _authMode,
              'check_mode': _checkMode,
              'header_name': _header.text.trim().isEmpty ? 'x-api-key' : _header.text.trim(),
              'expected_status': expected,
            });
          },
          child: Text(codexText(context, 'حفظ التعديلات')),
        ),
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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withOpacity(.7)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.primary.withOpacity(.09),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.hub_outlined, color: colors.primary, size: 25),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CONNECTED SERVICES',
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  codexText(context, 'تكاملات API والخدمات'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  codexText(context, 'إدارة الخدمات المتصلة ومراجعة إعداداتها وحالة الاتصال بها.'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withOpacity(.55),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    codexText(context, 'عدد التكاملات: $count'),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
