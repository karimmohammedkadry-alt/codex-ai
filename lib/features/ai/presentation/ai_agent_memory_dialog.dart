import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/localization/codex_localization.dart';

class AiAgentMemoryDialog extends ConsumerStatefulWidget {
  const AiAgentMemoryDialog({
    required this.agentId,
    required this.agentName,
    super.key,
  });

  final String agentId;
  final String agentName;

  @override
  ConsumerState<AiAgentMemoryDialog> createState() => _AiAgentMemoryDialogState();
}

class _AiAgentMemoryDialogState extends ConsumerState<AiAgentMemoryDialog> {
  late Future<_MemorySnapshot> _snapshot;

  @override
  void initState() {
    super.initState();
    _snapshot = _load();
  }

  Future<List<Map<String, dynamic>>> _loadEmployeeDirectory(SupabaseClient db) async {
    try {
      final directory = await db.rpc('get_codex_employee_directory');
      return (directory as List)
          .where((row) => row['is_active'] == true)
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } catch (_) {
      // AI memory remains usable when the caller cannot view the team directory.
      return [];
    }
  }

  Future<_MemorySnapshot> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      db.from('codex_ai_agent_memory')
          .select('id,owner_uid,memory_key,memory_value,memory_type,source_run_id,expires_at,updated_at')
          .eq('agent_id', widget.agentId)
          .order('updated_at', ascending: false)
          .limit(200),
      _loadEmployeeDirectory(db),
      db.from('codex_ai_agent_runs')
          .select('id,status,input_summary,created_at,requested_by_uid')
          .eq('agent_id', widget.agentId)
          .order('created_at', ascending: false)
          .limit(100),
    ]);

    final memories = (results[0] as List)
        .map((row) => Map<String, dynamic>.from(row)).toList();
    final users = (results[1] as List<Map<String, dynamic>>);
    final runs = (results[2] as List)
        .map((row) => Map<String, dynamic>.from(row)).toList();

    return _MemorySnapshot(memories, users, runs);
  }

  void _refresh() {
    if (mounted) setState(() => _snapshot = _load());
  }

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, value))));
    }
  }

  String _userLabel(Map<String, dynamic>? user) {
    if (user == null) return 'ذاكرة عامة مشتركة';
    final name = (user['full_name'] ?? '').toString().trim();
    final department = (user['department'] ?? '').toString().trim();
    return name.isEmpty
        ? user['firebase_uid'].toString()
        : '$name${department.isEmpty ? '' : ' • $department'}';
  }

  String _runLabel(BuildContext context, Map<String, dynamic> run) {
    final summary = (run['input_summary'] ?? '').toString().trim();
    final short = summary.length > 54 ? '${summary.substring(0, 54)}…' : summary;
    return '${codexText(context, run['status']?.toString() ?? 'حالة غير معروفة')} • ${short.isEmpty ? run['id'] : short}';
  }

  Future<void> _edit({
    required List<Map<String, dynamic>> users,
    required List<Map<String, dynamic>> runs,
    Map<String, dynamic>? existing,
  }) async {

    final key = TextEditingController(text: existing?['memory_key']?.toString() ?? '');
    final value = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(existing?['memory_value'] ?? <String, dynamic>{}),
    );
    final expiry = TextEditingController(
      text: existing?['expires_at'] == null
          ? ''
          : DateTime.tryParse(existing!['expires_at'].toString())?.toLocal().toIso8601String() ?? '',
    );

    final currentOwner = existing?['owner_uid']?.toString();
    bool isGlobal = existing != null && currentOwner == null;
    String ownerUid = users.any((user) => user['firebase_uid'] == currentOwner)
        ? currentOwner!
        : (users.isNotEmpty ? users.first['firebase_uid'].toString() : (currentOwner ?? ''));
    final currentType = existing?['memory_type']?.toString() ?? 'context';
    String memoryType = ['context', 'preference', 'fact', 'instruction'].contains(currentType)
        ? currentType
        : 'context';
    final currentRun = isGlobal ? null : existing?['source_run_id']?.toString();
    if (currentRun != null && !runs.any((run) => run['id']?.toString() == currentRun)) {
      try {
        final source = await ref.read(supabaseClientProvider)!
            .from('codex_ai_agent_runs')
            .select('id,status,input_summary,created_at,requested_by_uid')
            .eq('id', currentRun)
            .eq('agent_id', widget.agentId)
            .maybeSingle();
        if (source != null &&
            source['requested_by_uid']?.toString() == ownerUid) {
          runs.add(Map<String, dynamic>.from(source));
        }
      } catch (_) {
        // If the source is no longer visible, leave it unselected rather than
        // presenting an unverifiable run as a valid memory source.
      }
    }
    if (!mounted) {
      key.dispose();
      value.dispose();
      expiry.dispose();
      return;
    }
    String? sourceRunId = runs.any((run) =>
        run['id']?.toString() == currentRun &&
        run['requested_by_uid']?.toString() == ownerUid)
        ? currentRun
        : null;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocal) => AlertDialog(
          title: Text(codexText(context, existing == null ? 'إضافة ذاكرة' : 'تعديل الذاكرة')),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 640 ? MediaQuery.sizeOf(context).width * .88 : 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<bool>(
                    value: isGlobal,
                    decoration: InputDecoration(labelText: codexText(context, 'نطاق الذاكرة')),
                    items: [
                      DropdownMenuItem(value: true, child: Text(codexText(context, 'ذاكرة عامة مشتركة للوكيل'))),
                      DropdownMenuItem(value: false, child: Text(codexText(context, 'ذاكرة خاصة بموظف'))),
                    ],
                    onChanged: (next) {
                      if (next != null) {
                        setLocal(() {
                          isGlobal = next;
                          if (isGlobal) sourceRunId = null;
                        });
                      }
                    },
                  ),
                  if (!isGlobal && users.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: ownerUid,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: codexText(context, 'صاحب الذاكرة')),
                      items: [
                        for (final user in users)
                          DropdownMenuItem(
                            value: user['firebase_uid'].toString(),
                            child: Text(codexText(context, _userLabel(user)), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (next) {
                        if (next != null) {
                          setLocal(() {
                            ownerUid = next;
                            if (!runs.any((run) =>
                                run['id']?.toString() == sourceRunId &&
                                run['requested_by_uid']?.toString() == ownerUid)) {
                              sourceRunId = null;
                            }
                          });
                        }
                      },
                    ),
                  ],
                  if (!isGlobal && users.isEmpty)
                    Text(codexText(context, 'لا يوجد موظفون نشطون لإسناد ذاكرة خاصة إليهم.')),
                  const SizedBox(height: 10),
                  TextField(
                    controller: key,
                    maxLength: 120,
                    decoration: InputDecoration(
                      labelText: codexText(context, 'مفتاح الذاكرة'),
                      hintText: codexText(context, 'مثال: preferred_report_format'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: memoryType,
                    decoration: InputDecoration(labelText: codexText(context, 'نوع الذاكرة')),
                    items: [
                      DropdownMenuItem(value: 'context', child: Text(codexText(context, 'سياق'))),
                      DropdownMenuItem(value: 'preference', child: Text(codexText(context, 'تفضيل'))),
                      DropdownMenuItem(value: 'fact', child: Text(codexText(context, 'معلومة'))),
                      DropdownMenuItem(value: 'instruction', child: Text(codexText(context, 'تعليمات عمل'))),
                    ],
                    onChanged: (next) {
                      if (next != null) setLocal(() => memoryType = next);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: value,
                    minLines: 5,
                    maxLines: 10,
                    decoration: InputDecoration(
                      labelText: codexText(context, 'قيمة الذاكرة بصيغة JSON'),
                      hintText: '{"note": "value"}',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (!isGlobal) ...[
                    DropdownButtonFormField<String?>(
                      value: sourceRunId,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: codexText(context, 'عملية التشغيل المصدر (اختياري)')),
                      items: [
                        DropdownMenuItem<String?>(value: null, child: Text(codexText(context, 'بدون مصدر'))),
                        for (final run in runs.where((run) =>
                            run['requested_by_uid']?.toString() == ownerUid))
                          DropdownMenuItem<String?>(
                            value: run['id'].toString(),
                            child: Text(_runLabel(context, run), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (next) => setLocal(() => sourceRunId = next),
                    ),
                  ] else
                    Text(codexText(context, 'الذاكرة العامة لا ترتبط بتشغيل موظف بعينه.')),
                  const SizedBox(height: 8),
                  TextField(
                    controller: expiry,
                    decoration: InputDecoration(
                      labelText: codexText(context, 'انتهاء الصلاحية (اختياري)'),
                      hintText: '2027-01-31T23:59:00',
                      helperText: codexText(context, 'اتركه فارغًا إذا كانت الذاكرة بلا تاريخ انتهاء.'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(codexText(context, 'إلغاء')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(codexText(context, 'حفظ')),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !mounted) {
      key.dispose();
      value.dispose();
      expiry.dispose();
      return;
    }

    try {
      final memoryKey = key.text.trim();
      if (memoryKey.isEmpty) throw const FormatException('مفتاح الذاكرة مطلوب.');
      if (value.text.length > 6000) {
        throw const FormatException('قيمة الذاكرة أكبر من الحد المسموح (6000 حرف).');
      }
      final decoded = jsonDecode(value.text);
      if (decoded is! Map && decoded is! List) {
        throw const FormatException('قيمة الذاكرة يجب أن تكون كائن JSON أو قائمة JSON.');
      }

      DateTime? expiresAt;
      if (expiry.text.trim().isNotEmpty) {
        expiresAt = DateTime.tryParse(expiry.text.trim());
        if (expiresAt == null) {
          throw const FormatException('تاريخ انتهاء الصلاحية غير صحيح.');
        }
        if (!expiresAt.isAfter(DateTime.now())) {
          throw const FormatException('تاريخ الانتهاء يجب أن يكون في المستقبل.');
        }
      }

      final db = ref.read(supabaseClientProvider)!;
      if (!isGlobal && ownerUid.isEmpty) {
        throw const FormatException('اختر الموظف صاحب الذاكرة.');
      }
      final payload = <String, dynamic>{
        'agent_id': widget.agentId,
        'owner_uid': isGlobal ? null : ownerUid,
        'memory_key': memoryKey,
        'memory_value': decoded,
        'memory_type': memoryType,
        'source_run_id': isGlobal ? null : sourceRunId,
        'expires_at': expiresAt?.toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      if (existing == null) {
        await db.from('codex_ai_agent_memory')
            .insert(payload)
            .select('id')
            .single();
      } else {
        final updated = await db.from('codex_ai_agent_memory')
            .update(payload)
            .eq('id', existing['id'])
            .eq('agent_id', widget.agentId)
            .select('id')
            .maybeSingle();
        if (updated == null) {
          throw StateError('لم يتم تحديث الذاكرة؛ قد تكون غير موجودة أو لا تملك صلاحية تعديلها.');
        }
      }
      _message('تم حفظ الذاكرة.');
      _refresh();
    } catch (error) {
      _message('تعذر حفظ الذاكرة. تحقق من البيانات والصلاحيات وحاول مرة أخرى.');
    } finally {
      key.dispose();
      value.dispose();
      expiry.dispose();
    }
  }

  Future<void> _cleanupExpired() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'تنظيف الذاكرة المنتهية؟')),
        content: Text(codexText(context, 'سيتم حذف كل سجلات الذاكرة التي انتهت صلاحيتها لهذا الوكيل. لا يمكن التراجع عن الحذف.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, 'حذف المنتهي')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final deleted = await ref.read(supabaseClientProvider)!
          .from('codex_ai_agent_memory')
          .delete()
          .eq('agent_id', widget.agentId)
          .lt('expires_at', now)
          .select('id');
      _message('تم حذف ${(deleted as List).length} سجل ذاكرة منتهي.');
      _refresh();
    } catch (error) {
      _message('تعذر تنظيف الذاكرة المنتهية. حاول مرة أخرى.');
    }
  }

  Future<void> _delete(Map<String, dynamic> memory) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'حذف الذاكرة؟')),
        content: Text(codexText(context, 'سيتم حذف "${memory['memory_key']}" نهائيًا من ذاكرة هذا الوكيل لهذا الموظف.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(codexText(context, 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(codexText(context, 'حذف')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final deleted = await ref.read(supabaseClientProvider)!
          .from('codex_ai_agent_memory')
          .delete()
          .eq('id', memory['id'])
          .eq('agent_id', widget.agentId)
          .select('id')
          .maybeSingle();
      if (deleted == null) {
        throw StateError('لم يتم حذف الذاكرة؛ قد تكون حُذفت بالفعل أو لا تملك صلاحية حذفها.');
      }
      _message('تم حذف الذاكرة.');
      _refresh();
    } catch (error) {
      _message('تعذر حذف الذاكرة. تحقق من الصلاحيات وحاول مرة أخرى.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.of(context),
      child: AlertDialog(
        title: _AgentMemoryTitle(agentName: widget.agentName),
        content: SizedBox(
          width: MediaQuery.sizeOf(context).width < 840 ? MediaQuery.sizeOf(context).width * .88 : 760,
          height: MediaQuery.sizeOf(context).height * .72,
          child: FutureBuilder<_MemorySnapshot>(
            future: _snapshot,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text(codexText(context, 'تعذر تحميل الذاكرة. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.')));
              }
              final data = snapshot.data!;
              final usersById = {
                for (final user in data.users) user['firebase_uid'].toString(): user,
              };
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    codexText(context, 'يدعم الوكيل ذاكرة عامة مشتركة وذاكرة خاصة بكل موظف. الذاكرة المنتهية لا تُحمّل في سياق التشغيل.'),
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _edit(users: data.users, runs: data.runs),
                        icon: const Icon(Icons.add),
                        label: Text(codexText(context, 'إضافة ذاكرة')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _cleanupExpired,
                        icon: const Icon(Icons.cleaning_services_outlined),
                        label: Text(codexText(context, 'تنظيف المنتهي')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: data.memories.isEmpty
                        ? Center(child: Text(codexText(context, 'لا توجد سجلات ذاكرة لهذا الوكيل.')))
                        : ListView.separated(
                            itemCount: data.memories.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final memory = data.memories[index];
                              final owner = usersById[memory['owner_uid']?.toString()];
                              final expired = memory['expires_at'] != null &&
                                  (DateTime.tryParse(memory['expires_at'].toString())?.isBefore(DateTime.now()) ?? false);
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              memory['memory_key'].toString(),
                                              style: const TextStyle(fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                          if (expired)
                                            Chip(label: Text(codexText(context, 'منتهية'))),
                                          IconButton(
                                            tooltip: codexText(context, 'تعديل'),
                                            onPressed: () => _edit(
                                              users: data.users,
                                              runs: data.runs,
                                              existing: memory,
                                            ),
                                            icon: const Icon(Icons.edit_outlined),
                                          ),
                                          IconButton(
                                            tooltip: codexText(context, 'حذف'),
                                            onPressed: () => _delete(memory),
                                            icon: const Icon(Icons.delete_outline),
                                          ),
                                        ],
                                      ),
                                      Text(codexText(context, 'صاحب الذاكرة: ${_userLabel(owner)}')),
                                      Text(codexText(context, 'النوع: ${memory['memory_type']} • آخر تحديث: ${memory['updated_at']}'),
                                          style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                      if (memory['expires_at'] != null)
                                        Text(codexText(context, 'تنتهي: ${memory['expires_at']}'),
                                            style: const TextStyle(fontSize: 11)),
                                      if (memory['source_run_id'] != null)
                                        Text(codexText(context, 'مرتبطة بتشغيل: ${memory['source_run_id']}'),
                                            style: const TextStyle(fontSize: 11)),
                                      const SizedBox(height: 6),
                                      SelectableText(
                                        const JsonEncoder.withIndent('  ').convert(memory['memory_value']),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إغلاق'))),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
        ],
      ),
    );
  }
}

class _MemorySnapshot {
  const _MemorySnapshot(this.memories, this.users, this.runs);

  final List<Map<String, dynamic>> memories;
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> runs;
}


class _AgentMemoryTitle extends StatelessWidget {
  const _AgentMemoryTitle({required this.agentName});
  final String agentName;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
    ),
    child: Row(children: [
      const Icon(Icons.psychology_alt_rounded, color: Colors.white, size: 24),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('AGENT MEMORY', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 3),
        Text(codexText(context, 'ذاكرة الوكيل: $agentName'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
      ])),
    ]),
  );
}
