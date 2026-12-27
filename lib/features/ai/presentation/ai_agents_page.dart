import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/providers/core_providers.dart';
import 'ai_agent_console_dialog.dart';

class AiAgentsPage extends ConsumerStatefulWidget {
  const AiAgentsPage({super.key});

  @override
  ConsumerState<AiAgentsPage> createState() => _AiAgentsPageState();
}

class _AiAgentsPageState extends ConsumerState<AiAgentsPage> {
  bool _checkingProviders = false;
  List<Map<String, dynamic>>? _providers;
  String? _providerError;

  Future<void> _checkProviders() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) {
      setState(() => _providerError = codexText(context, 'تعذر الاتصال بالخدمة.'));
      return;
    }
    setState(() {
      _checkingProviders = true;
      _providerError = null;
    });
    try {
      final response = await db.functions.invoke(
        'codex-ai-agent-runtime',
        body: {'action': 'provider_status'},
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError('Provider diagnostics failed with HTTP ${response.status}.');
      }
      final payload = response.data;
      if (payload is! Map || payload['providers'] is! List) {
        throw StateError('Invalid provider diagnostics response.');
      }
      final rows = (payload['providers'] as List)
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
      if (!mounted) return;
      setState(() => _providers = rows);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _providers = null;
        _providerError = codexText(context, 'تعذر فحص مزودي الذكاء الاصطناعي. راجع الاتصال والصلاحيات.');
      });
    } finally {
      if (mounted) setState(() => _checkingProviders = false);
    }
  }

  Future<void> _openConsole(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AiAgentConsoleDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canView = policy?.allows(CodexPermission.viewAi) == true ||
        policy?.allows(CodexPermission.manageAi) == true;
    final canManage = policy?.allows(CodexPermission.manageAi) == true;
    final theme = Theme.of(context);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(
        title: Text(codexText(context, 'AI Agents & Runs'), style: const TextStyle(fontWeight: FontWeight.w900)),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [theme.colorScheme.primary.withOpacity(.16), theme.colorScheme.surface],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.12), borderRadius: BorderRadius.circular(17)),
                child: Icon(Icons.smart_toy_outlined, color: theme.colorScheme.primary, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(codexText(context, 'إدارة الوكلاء الذكيين'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 5),
                Text(codexText(context, 'إدارة تعريفات الوكلاء، مراجعة عمليات التشغيل، الأدوات، والموافقات من وحدة تحكم واحدة.'), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.45)),
              ])),
            ]),
          ),
          if (canManage) ...[
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.hub_outlined, color: theme.colorScheme.primary),
                      const SizedBox(width: 9),
                      Expanded(child: Text(codexText(context, 'حالة مزودي الذكاء الاصطناعي'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
                      IconButton(
                        tooltip: codexText(context, 'فحص الحالة'),
                        onPressed: _checkingProviders ? null : _checkProviders,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ]),
                    Text(
                      codexText(context, 'يعرض اكتمال الإعداد وإقرار المجانية فقط، بدون كشف المفاتيح أو إرسال طلب تجريبي للمزود.'),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        onPressed: _checkingProviders ? null : _checkProviders,
                        icon: _checkingProviders
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.health_and_safety_outlined),
                        label: Text(codexText(context, _checkingProviders ? 'جاري الفحص...' : 'فحص مزودي الخدمة')),
                      ),
                    ),
                    if (_providerError != null) ...[
                      const SizedBox(height: 8),
                      Text(_providerError!, style: TextStyle(color: theme.colorScheme.error)),
                    ],
                    if (_providers != null) ...[
                      const Divider(height: 22),
                      for (final provider in _providers!)
                        Builder(builder: (context) {
                          final ready = provider['ready'] == true;
                          final name = provider['provider']?.toString() ?? 'Provider';
                          final model = provider['model']?.toString() ?? '';
                          final missing = (provider['missing'] as List? ?? const [])
                              .map((value) => value.toString())
                              .toList(growable: false);
                          final details = <String>[
                            if (model.isNotEmpty) model,
                            if (missing.isNotEmpty) (isArabic ? 'ناقص: ' : 'Missing: ') + missing.join(', '),
                            if (missing.isEmpty && ready) (isArabic ? 'الإعداد مكتمل' : 'Configuration complete'),
                          ];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              ready ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                              color: ready ? Colors.green : theme.colorScheme.error,
                            ),
                            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(details.join(' • ')),
                            trailing: Text(
                              ready ? (isArabic ? 'مكتمل' : 'Configured') : (isArabic ? 'غير مكتمل' : 'Incomplete'),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: ready ? Colors.green : theme.colorScheme.error,
                              ),
                            ),
                          );
                        }),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (canView) ...[
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.history_rounded, color: theme.colorScheme.primary),
                    const SizedBox(width: 9),
                    Expanded(child: Text(codexText(context, 'الوكلاء وسجل التشغيل'), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 8),
                  Text(codexText(context, 'تفتح وحدة التحكم القائمة الكاملة للوكلاء وسجل التشغيل وتفاصيل استدعاءات الأدوات والموافقات.'), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => _openConsole(context),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: Text(codexText(context, canManage ? 'فتح وحدة تحكم الوكلاء' : 'عرض الوكلاء وعمليات التشغيل')),
                  ),
                ]),
              ),
            ),
          ] else
            Card(child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(codexText(context, 'ليس لديك صلاحية الوصول إلى AI Agents.'), textAlign: TextAlign.center),
            )),
        ],
      ),
    );
  }
}
