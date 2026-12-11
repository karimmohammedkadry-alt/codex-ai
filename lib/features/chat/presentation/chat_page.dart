import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key});
  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final _composer = TextEditingController();
  final _contactSearch = TextEditingController();
  final _messageSearch = TextEditingController();
  List<Map<String, dynamic>> _contacts = [];
  List<Map<String, dynamic>> _messages = [];
  Map<String, int> _unreadCounts = {};
  String? _uid;
  String? _recipient;
  bool _loading = true;
  bool _sending = false;
  bool _teamMode = false;
  String? _error;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _composer.dispose();
    _contactSearch.dispose();
    _messageSearch.dispose();
    _channel?.unsubscribe();
    super.dispose();
  }

  String _chatError(Object error) {
    if (error is PostgrestException) {
      switch (error.code) {
        case '42501':
          return 'قاعدة البيانات رفضت العملية بسبب الصلاحيات (42501). اطلب مراجعة chat.view أو team.view حسب نوع المحادثة.';
        case '42P01':
          return 'جدول المحادثات المطلوب غير موجود في قاعدة البيانات (42P01).';
        case '42703':
          return 'هناك عمود ناقص أو اسمه مختلف في قاعدة البيانات (42703).';
        default:
          return 'خطأ قاعدة بيانات ${error.code ?? 'غير معروف'}: ${error.message}';
      }
    }
    if (error is AuthException) return 'مشكلة في جلسة الدخول: ${error.message}';
    return 'تعذر إكمال العملية: $error';
  }

  Future<void> _load({bool showLoading = true}) async {
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (!mounted) return;
    if (client == null || uid == null) {
      setState(() { _loading = false; _error = 'يجب تسجيل الدخول أولاً.'; });
      return;
    }
    if (showLoading) {
      setState(() { _loading = true; _error = null; });
    } else {
      setState(() => _error = null);
    }
    try {
      _channel ??= client.channel('codex-internal-chat-$uid')
          .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'internal_messages', callback: (_) { if (mounted) _load(showLoading: false); })
          .subscribe();
      final raw = await client.from('chat_contacts').select('firebase_uid,full_name,username,role,job_title,department');
      final contacts = (raw as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((e) => e['firebase_uid'] != uid)
          .toList()
        ..sort((a,b) => ((a['full_name'] as String?) ?? '').compareTo((b['full_name'] as String?) ?? ''));
      final recipient = _recipient != null &&
              contacts.any((e) => e['firebase_uid'] == _recipient)
          ? _recipient
          : (contacts.isEmpty ? null : contacts.first['firebase_uid'] as String);
      final rows = await client.from('internal_messages')
          .select('id,sender_uid,recipient_uid,team_wide,body,created_at,read_at')
          .order('created_at', ascending: false)
          .limit(150);
      final messages = rows.map((e) => Map<String, dynamic>.from(e)).toList();

      if (recipient != null && !_teamMode) {
        final readAt = DateTime.now().toUtc().toIso8601String();
        try {
          await client.from('internal_messages')
              .update({'read_at': readAt})
              .eq('recipient_uid', uid)
              .eq('sender_uid', recipient)
              .eq('team_wide', false)
              .isFilter('read_at', null);
          for (final message in messages) {
            if (message['sender_uid'] == recipient && message['recipient_uid'] == uid &&
                message['team_wide'] != true && message['read_at'] == null) {
              message['read_at'] = readAt;
            }
          }
        } catch (_) {}
      }
      final unreadRows = await client.from('internal_messages')
          .select('sender_uid')
          .eq('recipient_uid', uid)
          .eq('team_wide', false)
          .isFilter('read_at', null)
          .limit(5000);
      final unreadCounts = <String, int>{};
      for (final row in unreadRows as List) {
        final sender = row['sender_uid'] as String?;
        if (sender != null) unreadCounts[sender] = (unreadCounts[sender] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _uid = uid;
        _contacts = contacts;
        _recipient = recipient;
        _messages = messages;
        _unreadCounts = unreadCounts;
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() {
        _loading = false;
        _error = _chatError(error);
      });
    }
  }

  int _unreadCount(String senderUid) => _unreadCounts[senderUid] ?? 0;

  int get _totalUnread => _contacts.fold<int>(0, (sum, contact) => sum + _unreadCount(contact['firebase_uid'] as String));

  Future<void> _selectRecipient(String? value) async {
    setState(() => _recipient = value);
    await _load(showLoading: false);
  }

  String _senderName(String? uid) {
    for (final contact in _contacts) {
      if (contact['firebase_uid'] == uid) {
        return (contact['full_name'] as String?) ?? (contact['username'] as String?) ?? 'عضو الفريق';
      }
    }
    return uid == _uid ? 'أنت' : 'عضو الفريق';
  }

  List<Map<String, dynamic>> get _visibleMessages {
    final query = _messageSearch.text.trim().toLowerCase();
    final values = _messages.where((m) {
      final body = (m['body'] as String? ?? '').toLowerCase();
      if (query.isNotEmpty && !body.contains(query)) return false;
      if (m['team_wide'] == true) return _teamMode;
      if (_teamMode || _uid == null || _recipient == null) return false;
      return (m['sender_uid'] == _uid && m['recipient_uid'] == _recipient) ||
          (m['sender_uid'] == _recipient && m['recipient_uid'] == _uid);
    }).toList();
    values.sort((a, b) => DateTime.parse(a['created_at'] as String)
        .compareTo(DateTime.parse(b['created_at'] as String)));
    return values;
  }

  Future<void> _send() async {
    final body = _composer.text.trim();
    if (body.isEmpty || _sending) return;
    if (!_teamMode && _recipient == null) return;
    final client = ref.read(supabaseClientProvider);
    if (client == null || _uid == null) return;
    setState(() => _sending = true);
    try {
      await client.from('internal_messages').insert({
        'sender_uid': _uid,
        'recipient_uid': _teamMode ? null : _recipient,
        'team_wide': _teamMode,
        'body': body,
      });
      _composer.clear();
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_chatError(error))),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String get _conversationName {
    if (_teamMode) return 'إعلانات الفريق';
    for (final c in _contacts) {
      if (c['firebase_uid'] == _recipient) {
        return (c['full_name'] as String?) ?? (c['username'] as String?) ?? 'عضو الفريق';
      }
    }
    return 'اختر عضو الفريق';
  }

  @override
  Widget build(BuildContext context) {
    final canAnnounce = ref.watch(accessPolicyProvider).maybeWhen(
      data: (p) => p.allows(CodexPermission.announceTeam),
      orElse: () => false,
    );
    final theme = Theme.of(context);
    final messages = _visibleMessages;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مركز المحادثات', style: TextStyle(fontWeight: FontWeight.w900)),
            Text('رسائل الفريق المباشرة', style: TextStyle(fontSize: 11)),
          ]),
          actions: [
            if (_totalUnread > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 4),
                child: Text('غير مقروء: $_totalUnread', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded), tooltip: 'تحديث'),
            const SizedBox(width: 8),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.cloud_off_rounded, size: 44, color: Colors.orange),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
                    ]),
                  ))
                : Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(children: [
                      if (canAnnounce)
                        SwitchListTile(
                          value: _teamMode,
                          onChanged: (v) => setState(() => _teamMode = v),
                          title: const Text('إعلان للفريق كله', style: TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: const Text('متاح لأصحاب صلاحية الإعلان'),
                          secondary: const Icon(Icons.campaign_outlined),
                        ),
                      if (!_teamMode)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(children: [
                            TextField(
                              controller: _contactSearch,
                              decoration: InputDecoration(
                                hintText: 'ابحث عن عضو الفريق',
                                prefixIcon: const Icon(Icons.search),
                                isDense: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                            const SizedBox(height: 8),
                            Builder(builder: (context) {
                              final query = _contactSearch.text.trim().toLowerCase();
                              final filtered = _contacts.where((c) {
                                final name = '${c['full_name'] ?? ''} ${c['username'] ?? ''} ${c['job_title'] ?? ''}'.toLowerCase();
                                return query.isEmpty || name.contains(query) || c['firebase_uid'] == _recipient;
                              }).toList();
                              return DropdownButtonFormField<String>(
                                initialValue: _recipient,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: 'المحادثة مع',
                                  prefixIcon: const Icon(Icons.person_outline_rounded),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                items: filtered.map((c) {
                                  final unread = _unreadCount(c['firebase_uid'] as String);
                                  return DropdownMenuItem<String>(
                                    value: c['firebase_uid'] as String,
                                    child: Row(children: [
                                      Expanded(child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text((c['full_name'] as String?) ?? (c['username'] as String?) ?? 'عضو الفريق'),
                                          if ((c['job_title'] as String? ?? '').isNotEmpty)
                                            Text(c['job_title'] as String, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                        ],
                                      )),
                                      if (unread > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                          decoration: BoxDecoration(color: theme.colorScheme.primary, borderRadius: BorderRadius.circular(20)),
                                          child: Text('$unread', style: TextStyle(color: theme.colorScheme.onPrimary, fontSize: 10, fontWeight: FontWeight.w800)),
                                        ),
                                    ]),
                                  );
                                }).toList(),
                                onChanged: _selectRecipient,
                              );
                            }),
                          ]),
                        ),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: theme.dividerColor.withOpacity(.5)),
                          ),
                          child: Column(children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest.withOpacity(.5),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                              ),
                              child: Row(children: [
                                Icon(_teamMode ? Icons.groups_rounded : Icons.person_rounded, color: theme.colorScheme.primary),
                                const SizedBox(width: 9),
                                Expanded(child: Text(_conversationName, style: const TextStyle(fontWeight: FontWeight.w900))),
                                Text(messages.length.toString() + ' رسالة', style: theme.textTheme.bodySmall),
                              ]),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                              child: TextField(
                                controller: _messageSearch,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText: 'ابحث داخل رسائل المحادثة الحالية',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: _messageSearch.text.isEmpty ? null : IconButton(
                                    onPressed: () {
                                      _messageSearch.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                                  isDense: true,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            Expanded(
                              child: messages.isEmpty
                                  ? Center(child: Text(
                                      _messageSearch.text.trim().isNotEmpty
                                          ? 'لا توجد رسائل تطابق البحث.'
                                          : 'لا توجد رسائل بعد. ابدأ المحادثة الآن.',
                                      style: theme.textTheme.bodyMedium,
                                    ))
                                  : ListView.builder(
                                      padding: const EdgeInsets.all(12),
                                      itemCount: messages.length,
                                      itemBuilder: (context, index) {
                                        final m = messages[index];
                                        final mine = m['sender_uid'] == _uid;
                                        final dt = DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal();
                                        final time = dt == null ? '' :
                                            dt.hour.toString().padLeft(2, '0') + ':' + dt.minute.toString().padLeft(2, '0');
                                        return Align(
                                          alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                                          child: Container(
                                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
                                            margin: const EdgeInsets.only(bottom: 9),
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: mine ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHighest,
                                              borderRadius: BorderRadius.circular(15),
                                            ),
                                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                              if (_teamMode)
                                                Text(mine ? 'أنت' : _senderName(m['sender_uid'] as String?), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : theme.colorScheme.primary)),
                                              Text(m['body'] as String? ?? '', style: TextStyle(color: mine ? Colors.white : theme.colorScheme.onSurface, height: 1.5)),
                                              const SizedBox(height: 4),
                                              Row(mainAxisSize: MainAxisSize.min, children: [
                                                Text(time, style: TextStyle(fontSize: 9, color: mine ? Colors.white70 : theme.colorScheme.onSurfaceVariant)),
                                                if (mine && !_teamMode) ...[
                                                  const SizedBox(width: 6),
                                                  Text(m['read_at'] == null ? 'تم الإرسال' : 'تمت القراءة',
                                                    style: TextStyle(fontSize: 9, color: mine ? Colors.white70 : theme.colorScheme.onSurfaceVariant)),
                                                ],
                                              ]),
                                            ]),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                            const Divider(height: 1),
                            Padding(
                              padding: const EdgeInsets.all(11),
                              child: Row(children: [
                                Expanded(child: TextField(
                                  controller: _composer,
                                  minLines: 1,
                                  maxLines: 4,
                                  decoration: InputDecoration(
                                    hintText: _teamMode ? 'اكتب إعلان الفريق...' : 'اكتب رسالتك...',
                                    filled: true,
                                    fillColor: theme.colorScheme.surfaceContainerHighest.withOpacity(.45),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                                  ),
                                )),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: FilledButton(
                                    onPressed: _sending || (!_teamMode && _recipient == null) ? null : _send,
                                    style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                                    child: _sending
                                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                        : const Icon(Icons.send_rounded),
                                  ),
                                ),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                    ]),
                  ),
      ),
    );
  }
}
