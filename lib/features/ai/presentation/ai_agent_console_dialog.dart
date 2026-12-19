import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class AiAgentConsoleDialog extends ConsumerStatefulWidget {
  const AiAgentConsoleDialog({super.key});
  @override ConsumerState<AiAgentConsoleDialog> createState() => _AiAgentConsoleDialogState();
}

class _AiAgentConsoleDialogState extends ConsumerState<AiAgentConsoleDialog> {
  late Future<List<Map<String, dynamic>>> _agents;
  @override void initState() { super.initState(); _agents = _load(); }
  Future<List<Map<String, dynamic>>> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final policy = ref.read(accessPolicyProvider).valueOrNull;
    if (policy?.allows(CodexPermission.viewAi) != true && policy?.allows(CodexPermission.manageAi) != true) throw StateError('ليس لديك صلاحية عرض الوكلاء');
    final rows = await db.from('codex_ai_agents').select().order('created_at', ascending: false);
    return rows.map((r) => Map<String, dynamic>.from(r)).toList();
  }
  void _refresh() => setState(() => _agents = _load());
  Future<void> _create() async {
    final name = TextEditingController();
    final description = TextEditingController();
    final instructions = TextEditingController();
    String department = 'management';
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) => AlertDialog(
      title: const Text('إنشاء AI Agent'),
      content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الوكيل')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        DropdownButtonFormField<String>(value: department, decoration: const InputDecoration(labelText: 'القسم'), items: const [
          DropdownMenuItem(value: 'management', child: Text('الإدارة')), DropdownMenuItem(value: 'sales', child: Text('المبيعات')),
          DropdownMenuItem(value: 'marketing', child: Text('التسويق')), DropdownMenuItem(value: 'media', child: Text('الميديا')),
        ], onChanged: (v) => setLocal(() => department = v ?? 'management')),
        TextField(controller: instructions, minLines: 3, maxLines: 5, decoration: const InputDecoration(labelText: 'تعليمات الوكيل')),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, name.text.trim().isNotEmpty), child: const Text('إنشاء'))],
    )));
    if (ok == true && mounted) {
      try { final db = ref.read(supabaseClientProvider)!; final key = name.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+ _refresh(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء الوكيل: $e'))); }
    }
    name.dispose(); description.dispose(); instructions.dispose();
  }
  Future<void> _toggle(Map<String, dynamic> agent, bool enabled) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try { await ref.read(supabaseClientProvider)!.from('codex_ai_agents').update({'enabled': enabled, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', agent['id']); _refresh(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الوكيل: $e'))); }
  }
  @override Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) == true;
    return Directionality(textDirection: TextDirection.rtl, child: AlertDialog(
      title: const Text('إدارة AI Agents'),
      content: SizedBox(width: 620, height: MediaQuery.sizeOf(context).height * .65, child: FutureBuilder<List<Map<String, dynamic>>>(future: _agents, builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text('تعذر تحميل الوكلاء: ' + snap.error.toString()));
        final agents = snap.data ?? [];
        return ListView(children: [
          Row(children: [Expanded(child: Text('عدد الوكلاء: ' + agents.length.toString())), if (canManage) FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add), label: const Text('وكيل جديد'))]),
          for (final agent in agents) Card(child: ListTile(
            leading: const Icon(Icons.smart_toy_outlined),
            title: Text(agent['name']?.toString() ?? 'Agent'),
            subtitle: Text((agent['description']?.toString() ?? '') + ' • القسم: ' + (agent['department_key']?.toString() ?? '—')),
            trailing: canManage ? Switch(value: agent['enabled'] == true, onChanged: (v) => _toggle(agent, v)) : Icon(agent['enabled'] == true ? Icons.check_circle : Icons.pause_circle),
          )),
          const SizedBox(height: 12),
          const Text('الأساس الخلفي أصبح جاهزًا لتعريف الوكلاء والأدوات والذاكرة وسجل التشغيل. ربط مزود النموذج وتشغيل الأدوات فعليًا يحتاج استكمال محرك التنفيذ الآمن ومفاتيح المزود.', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]);
      })),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')), IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh))],
    ));
  }
}), ''); if (key.isEmpty) throw StateError('اسم الوكيل يجب أن يحتوي على حرف أو رقم إنجليزي.'); await db.from('codex_ai_agents').insert({'agent_key': key, 'name': name.text.trim(), 'description': description.text.trim(), 'department_key': department, 'system_instructions': instructions.text.trim(), 'created_by_uid': db.auth.currentUser!.id, 'requires_approval_by_default': true, 'memory_enabled': true, 'max_tool_calls_per_run': 8}); _refresh(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء الوكيل: $e'))); }
    }
    name.dispose(); description.dispose(); instructions.dispose();
  }
  Future<void> _toggle(Map<String, dynamic> agent, bool enabled) async {
    if (ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) != true) return;
    try { await ref.read(supabaseClientProvider)!.from('codex_ai_agents').update({'enabled': enabled, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', agent['id']); _refresh(); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الوكيل: $e'))); }
  }
  @override Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageAi) == true;
    return Directionality(textDirection: TextDirection.rtl, child: AlertDialog(
      title: const Text('إدارة AI Agents'),
      content: SizedBox(width: 620, height: MediaQuery.sizeOf(context).height * .65, child: FutureBuilder<List<Map<String, dynamic>>>(future: _agents, builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return Center(child: Text('تعذر تحميل الوكلاء: ' + snap.error.toString()));
        final agents = snap.data ?? [];
        return ListView(children: [
          Row(children: [Expanded(child: Text('عدد الوكلاء: ' + agents.length.toString())), if (canManage) FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add), label: const Text('وكيل جديد'))]),
          for (final agent in agents) Card(child: ListTile(
            leading: const Icon(Icons.smart_toy_outlined),
            title: Text(agent['name']?.toString() ?? 'Agent'),
            subtitle: Text((agent['description']?.toString() ?? '') + ' • القسم: ' + (agent['department_key']?.toString() ?? '—')),
            trailing: canManage ? Switch(value: agent['enabled'] == true, onChanged: (v) => _toggle(agent, v)) : Icon(agent['enabled'] == true ? Icons.check_circle : Icons.pause_circle),
          )),
          const SizedBox(height: 12),
          const Text('الأساس الخلفي أصبح جاهزًا لتعريف الوكلاء والأدوات والذاكرة وسجل التشغيل. ربط مزود النموذج وتشغيل الأدوات فعليًا يحتاج استكمال محرك التنفيذ الآمن ومفاتيح المزود.', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]);
      })),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')), IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh))],
    ));
  }
}