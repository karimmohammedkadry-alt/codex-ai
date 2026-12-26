import 'dart:async';

import '../../../core/localization/codex_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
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
  PlatformFile? _selectedAttachment;
  int? _selectedAttachmentSize;
  final Map<String, List<Map<String, dynamic>>> _attachmentsByMessage = {};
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
  Timer? _conversationRefreshDebounce;
  bool _refreshingConversation = false;
  bool _refreshConversationRequested = false;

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
    _conversationRefreshDebounce?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }

  String _chatError(Object error) {
    if (error is PostgrestException) {
      switch (error.code) {
        case '42501':
          return 'ليست لديك صلاحية تنفيذ هذا الإجراء في المحادثة.';
        case '42P01':
          return 'تعذر فتح المحادثة حاليًا. حاول مرة أخرى أو تواصل مع مسؤول النظام.';
        case '42703':
          return 'تعذر عرض بعض بيانات المحادثة. حاول مرة أخرى.';
        default:
          return 'حدثت مشكلة أثناء تنفيذ العملية. حاول مرة أخرى.';
      }
    }
    if (error is StateError) return error.message.toString();
    if (error is AuthException) return 'انتهت جلسة الدخول أو تعذر التحقق منها. سجّل الدخول مرة أخرى.';
    return 'تعذر إكمال العملية الآن. حاول مرة أخرى.';
  }

  static const int _messagePageSize=150;
  bool _hasOlderMessages=false;
  bool _loadingOlderMessages=false;
  bool _unreadCountsMayBeTruncated=false;
  int _messageOffset=0;

  Future<List<dynamic>> _fetchMessagePage(
    dynamic client,
    String uid,
    String? recipient, {
    required int offset,
  }) async {
    final end=offset+_messagePageSize;
    if(_teamMode){
      return await client.from('internal_messages')
          .select('id,sender_uid,recipient_uid,team_wide,body,created_at,read_at')
          .eq('team_wide',true)
          .order('created_at',ascending:false)
          .order('id',ascending:false)
          .range(offset,end);
    }
    if(recipient==null)return <dynamic>[];
    return await client.from('internal_messages')
        .select('id,sender_uid,recipient_uid,team_wide,body,created_at,read_at')
        .eq('team_wide',false)
        .or('and(sender_uid.eq.$uid,recipient_uid.eq.$recipient),and(sender_uid.eq.$recipient,recipient_uid.eq.$uid)')
        .order('created_at',ascending:false)
        .order('id',ascending:false)
        .range(offset,end);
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
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'internal_messages',
            callback: (payload) {
              final row = payload.newRecord;
              final sender = row['sender_uid'] as String?;
              final recipient = row['recipient_uid'] as String?;
              final teamWide = row['team_wide'] == true;
              if (teamWide) {
                if (_teamMode) _scheduleConversationRefresh();
                return;
              }
              if (sender == null || recipient == null) return;
              if (sender == uid) {
                if (!_teamMode && _recipient == recipient) _scheduleConversationRefresh();
                return;
              }
              if (recipient == uid) {
                if (!_teamMode && _recipient == sender) {
                  _scheduleConversationRefresh();
                } else if (mounted) {
                  setState(() {
                    _unreadCounts[sender] = (_unreadCounts[sender] ?? 0) + 1;
                  });
                }
              }
            },
          )
          .subscribe();
      final rawContacts = <Map<String, dynamic>>[];
      const contactPageSize = 500;
      var contactOffset = 0;
      while (true) {
        final page = await client.from('chat_contacts')
            .select('firebase_uid,full_name,username,role,job_title,department')
            .order('firebase_uid')
            .range(contactOffset, contactOffset + contactPageSize - 1);
        rawContacts.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < contactPageSize) break;
        contactOffset += page.length;
      }
      final contacts = rawContacts
          .where((e) => e['firebase_uid'] != uid)
          .toList()
        ..sort((a,b) => ((a['full_name'] as String?) ?? '').compareTo((b['full_name'] as String?) ?? ''));
      final recipient = _recipient != null &&
              contacts.any((e) => e['firebase_uid'] == _recipient)
          ? _recipient
          : (contacts.isEmpty ? null : contacts.first['firebase_uid'] as String);
      final rows=await _fetchMessagePage(client,uid,recipient,offset:0);
      final messages=rows.take(_messagePageSize)
          .map((e)=>Map<String,dynamic>.from(e)).toList();
      if(_messages.isEmpty){
        _hasOlderMessages=rows.length>_messagePageSize;
        _messageOffset=messages.length;
      }else{
        final loadedIds=_messages.map((message)=>message['id']).toSet();
        _messageOffset+=messages.where((message)=>!loadedIds.contains(message['id'])).length;
      }
      final messageIds = messages.map((m) => m['id'] as String).toList();
      List<dynamic> attachmentRows = [];
      if (messageIds.isNotEmpty) {
        try {
          attachmentRows = await client.from('chat_message_attachments')
              .select('id,message_id,file_name,storage_path,content_type,file_size,created_at')
              .inFilter('message_id', messageIds);
        } on PostgrestException catch (error) {
          // Keep legacy chat available until the attachment migration is deployed.
          if (error.code != '42P01') rethrow;
        }
      }
      final attachmentsByMessage = <String, List<Map<String, dynamic>>>{};
      for (final row in attachmentRows) {
        final item = Map<String, dynamic>.from(row);
        final messageId = item['message_id'] as String;
        (attachmentsByMessage[messageId] ??= <Map<String, dynamic>>[]).add(item);
      }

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
      final unreadRows = <Map<String, dynamic>>[];
      const unreadPageSize = 1000;
      var unreadOffset = 0;
      while (true) {
        final page = await client.from('internal_messages')
            .select('id,sender_uid')
            .eq('recipient_uid', uid)
            .eq('team_wide', false)
            .isFilter('read_at', null)
            .order('id')
            .range(unreadOffset, unreadOffset + unreadPageSize - 1);
        unreadRows.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < unreadPageSize) break;
        unreadOffset += page.length;
      }
      final unreadCounts = <String, int>{};
      for (final row in unreadRows) {
        final sender = row['sender_uid'] as String?;
        if (sender != null) unreadCounts[sender] = (unreadCounts[sender] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _uid = uid;
        _contacts = contacts;
        _recipient = recipient;
        final mergedMessages=<String,Map<String,dynamic>>{
          for(final message in _messages) message['id'] as String:message,
          for(final message in messages) message['id'] as String:message,
        };
        _messages=mergedMessages.values.toList()
          ..sort((a,b)=>DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
        _attachmentsByMessage.addAll(attachmentsByMessage);
        _unreadCounts = unreadCounts;
        _unreadCountsMayBeTruncated = false;
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() {
        _loading = false;
        _error = _chatError(error);
      });
    }
  }

  /// Coalesce bursts of Realtime inserts into one scoped refresh.
  /// This avoids issuing a full active-conversation query for every row in a
  /// rapid multi-message delivery while keeping the UI responsive.
  void _scheduleConversationRefresh() {
    if (!mounted) return;
    _conversationRefreshDebounce?.cancel();
    _conversationRefreshDebounce = Timer(
      const Duration(milliseconds: 140),
      () {
        if (mounted) unawaited(_refreshConversation());
      },
    );
  }

  /// Refreshes only the active conversation. It deliberately avoids reloading
  /// the contacts directory and every unread message after a single realtime event.
  Future<void> _refreshConversation() async {
    if (_refreshingConversation) {
      _refreshConversationRequested = true;
      return;
    }
    final client = ref.read(supabaseClientProvider);
    final uid = client?.auth.currentUser?.id;
    if (client == null || uid == null || !mounted) return;
    _refreshingConversation = true;
    final recipient = _recipient;
    final teamMode = _teamMode;
    var markedRead = false;
    try {
      final rows = await _fetchMessagePage(client, uid, recipient, offset: 0);
      final messages = rows
          .take(_messagePageSize)
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
      final messageIds = messages.map((message) => message['id'] as String).toList();
      final attachmentRows = <dynamic>[];
      if (messageIds.isNotEmpty) {
        try {
          attachmentRows.addAll(await client
              .from('chat_message_attachments')
              .select('id,message_id,file_name,storage_path,content_type,file_size,created_at')
              .inFilter('message_id', messageIds));
        } on PostgrestException catch (error) {
          if (error.code != '42P01') rethrow;
        }
      }
      final grouped = <String, List<Map<String, dynamic>>>{};
      for (final row in attachmentRows) {
        final attachment = Map<String, dynamic>.from(row);
        final messageId = attachment['message_id'] as String;
        (grouped[messageId] ??= <Map<String, dynamic>>[]).add(attachment);
      }

      if (recipient != null && !teamMode) {
        final readAt = DateTime.now().toUtc().toIso8601String();
        try {
          await client
              .from('internal_messages')
              .update({'read_at': readAt})
              .eq('recipient_uid', uid)
              .eq('sender_uid', recipient)
              .eq('team_wide', false)
              .isFilter('read_at', null);
          markedRead = true;
          for (final message in messages) {
            if (message['sender_uid'] == recipient &&
                message['recipient_uid'] == uid &&
                message['read_at'] == null) {
              message['read_at'] = readAt;
            }
          }
        } catch (_) {
          // The conversation remains readable even if read receipts fail.
        }
      }

      if (!mounted ||
          _uid != uid ||
          _recipient != recipient ||
          _teamMode != teamMode) {
        return;
      }
      final loadedIds = _messages.map((message) => message['id']).toSet();
      final newlyLoadedCount = messages
          .where((message) => !loadedIds.contains(message['id']))
          .length;
      final hadNoMessages = _messages.isEmpty;
      setState(() {
        if (markedRead && recipient != null && !teamMode) {
          _unreadCounts[recipient] = 0;
        }
        if (hadNoMessages) {
          _hasOlderMessages = rows.length > _messagePageSize;
          _messageOffset = messages.length;
        } else if (newlyLoadedCount > 0) {
          _messageOffset += newlyLoadedCount;
        }
        final merged = <String, Map<String, dynamic>>{
          for (final message in _messages)
            message['id'] as String: message,
          for (final message in messages)
            message['id'] as String: message,
        };
        _messages = merged.values.toList()
          ..sort((a, b) => DateTime.parse(b['created_at'] as String)
              .compareTo(DateTime.parse(a['created_at'] as String)));
        _attachmentsByMessage.addAll(grouped);
      });
    } catch (error) {
      if (mounted && _messages.isEmpty) {
        setState(() => _error = _chatError(error));
      }
    } finally {
      _refreshingConversation = false;
      if (_refreshConversationRequested && mounted) {
        _refreshConversationRequested = false;
        _scheduleConversationRefresh();
      }
    }
  }

  Future<void> _loadOlderMessages() async {
    if(_loadingOlderMessages||!_hasOlderMessages||_uid==null)return;
    final client=ref.read(supabaseClientProvider);
    if(client==null)return;
    setState(()=>_loadingOlderMessages=true);
    try{
      final rows=await _fetchMessagePage(client,_uid!,_recipient,offset:_messageOffset);
      final older=rows.take(_messagePageSize)
          .map((e)=>Map<String,dynamic>.from(e)).toList();
      final ids=older.map((message)=>message['id'] as String).toList();
      final attachmentRows=<dynamic>[];
      if(ids.isNotEmpty){
        try{
          attachmentRows.addAll(await client.from('chat_message_attachments')
              .select('id,message_id,file_name,storage_path,content_type,file_size,created_at')
              .inFilter('message_id',ids));
        }on PostgrestException catch(error){
          if(error.code!='42P01')rethrow;
        }
      }
      final grouped=<String,List<Map<String,dynamic>>>{};
      for(final raw in attachmentRows){
        final item=Map<String,dynamic>.from(raw);
        (grouped[item['message_id'] as String]??=<Map<String,dynamic>>[]).add(item);
      }
      if(!mounted)return;
      setState((){
        _messages=[..._messages,...older]
          ..sort((a,b)=>DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
        _attachmentsByMessage.addAll(grouped);
        _messageOffset+=older.length;
        _hasOlderMessages=rows.length>_messagePageSize;
        _loadingOlderMessages=false;
      });
    }catch(error){
      if(!mounted)return;
      setState(()=>_loadingOlderMessages=false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text('${codexText(context, 'تعذر تحميل الرسائل الأقدم')}: ${codexText(context, _chatError(error))}')),
      );
    }
  }

  int _unreadCount(String senderUid) => _unreadCounts[senderUid] ?? 0;

  int get _totalUnread => _contacts.fold<int>(0, (sum, contact) => sum + _unreadCount(contact['firebase_uid'] as String));

  Future<void> _selectRecipient(String? value) async {
    setState(() { _recipient = value; _selectedAttachment = null; _selectedAttachmentSize = null; _messages.clear(); _attachmentsByMessage.clear(); _hasOlderMessages=false; _messageOffset=0; });
    await _refreshConversation();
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
      final messageId = m['id'] as String?;
      final fileNames = messageId == null ? '' :
          (_attachmentsByMessage[messageId] ?? []).map((a) => a['file_name']?.toString() ?? '').join(' ').toLowerCase();
      if (query.isNotEmpty && !body.contains(query) && !fileNames.contains(query)) return false;
      if (m['team_wide'] == true) return _teamMode;
      if (_teamMode || _uid == null || _recipient == null) return false;
      return (m['sender_uid'] == _uid && m['recipient_uid'] == _recipient) ||
          (m['sender_uid'] == _recipient && m['recipient_uid'] == _uid);
    }).toList();
    values.sort((a, b) => DateTime.parse(a['created_at'] as String)
        .compareTo(DateTime.parse(b['created_at'] as String)));
    return values;
  }

  String _mimeFor(PlatformFile file) {
    switch ((file.extension ?? '').toLowerCase()) {
      case 'pdf': return 'application/pdf';
      case 'jpg':
      case 'jpeg': return 'image/jpeg';
      case 'png': return 'image/png';
      case 'webp': return 'image/webp';
      case 'txt': return 'text/plain';
      case 'doc': return 'application/msword';
      case 'docx': return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xlsx': return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      default: return 'application/octet-stream';
    }
  }

  Future<void> _pickAttachment() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'txt', 'doc', 'docx', 'xlsx'],
      );
      if (file == null) return;
      final size = file.lengthSync() ?? await file.length();
      if (size == null || size <= 0 || size > 20 * 1024 * 1024) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'الملف فارغ أو أكبر من الحد المسموح (20 ميجابايت).'))),
        );
        return;
      }
      if (mounted) setState(() { _selectedAttachment = file; _selectedAttachmentSize = size; });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر اختيار الملف. تحقق من أذونات الوصول وحاول مرة أخرى.'))),
      );
    }
  }

  Future<void> _openAttachment(Map<String, dynamic> attachment) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    try {
      final url = await client.storage.from('codex-chat-files')
          .createSignedUrl(attachment['storage_path'] as String, 300);
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر فتح الملف على هذا الجهاز.'))),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر فتح المرفق. تحقق من صلاحية الوصول ونوع الملف.'))),
      );
    }
  }

  Future<void> _send() async {
    final typedBody = _composer.text.trim();
    final file = _selectedAttachment;
    if ((typedBody.isEmpty && file == null) || _sending) return;
    if (!_teamMode && _recipient == null) return;
    final client = ref.read(supabaseClientProvider);
    if (client == null || _uid == null) return;
    final sendRecipient = _recipient;
    final sendTeamMode = _teamMode;
    final sendUid = _uid!;
    final pendingId = 'pending-${DateTime.now().microsecondsSinceEpoch}';
    final pendingCreatedAt = DateTime.now().toUtc().toIso8601String();
    final messageBody = typedBody.isEmpty && file != null
        ? '📎 ${file.name}'
        : typedBody;
    setState(() {
      _sending = true;
      _composer.clear();
      _messages.add({
        'id': pendingId,
        'sender_uid': _uid,
        'recipient_uid': _teamMode ? null : _recipient,
        'team_wide': _teamMode,
        'body': messageBody,
        'created_at': pendingCreatedAt,
        'read_at': null,
        'pending': true,
      });
    });
    try {
      if (file != null) {
        try {
          await client.from('chat_message_attachments').select('id').limit(1);
        } on PostgrestException catch (error) {
          if (error.code == '42P01') {
            throw StateError('إرسال المرفقات غير متاح حاليًا. يمكنك إرسال الرسائل النصية.');
          }
          rethrow;
        }
      }
      final fileBytes = file == null ? null : await file.readAsBytes();
      if (file != null &&
          (fileBytes == null || fileBytes.isEmpty || fileBytes.length > 20 * 1024 * 1024)) {
        throw StateError('حجم الملف غير صالح أو يتجاوز 20 ميجابايت.');
      }
      final message = await client.from('internal_messages').insert({
        'sender_uid': sendUid,
        'recipient_uid': sendTeamMode ? null : sendRecipient,
        'team_wide': sendTeamMode,
        'body': messageBody,
      }).select('id,sender_uid,recipient_uid,team_wide,body,created_at,read_at').single();
      if (file != null && fileBytes != null) {
        final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        final storagePath = '$_uid/${message['id']}/$safeName';
        final mime = _mimeFor(file);
        try {
          await client.storage.from('codex-chat-files').uploadBinary(
            storagePath,
            fileBytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
          final savedAttachment = await client
              .from('chat_message_attachments')
              .insert({
                'message_id': message['id'],
                'sender_uid': _uid,
                'file_name': file.name,
                'storage_path': storagePath,
                'content_type': mime,
                'file_size': fileBytes.length,
              })
              .select('id,message_id,file_name,storage_path,content_type,file_size,created_at')
              .single();
          _attachmentsByMessage[message['id'] as String] = [
            ...?_attachmentsByMessage[message['id'] as String],
            Map<String, dynamic>.from(savedAttachment),
          ];
        } catch (attachmentError) {
          var storageCleaned = true;
          try {
            await client.storage.from('codex-chat-files').remove([storagePath]);
          } catch (_) {
            storageCleaned = false;
          }
          var messageCleaned = false;
          try {
            await client.rpc('cleanup_failed_codex_chat_attachment_message', params: {
              'p_message_id': message['id'],
              'p_expected_body': messageBody,
            });
            messageCleaned = true;
          } catch (_) {
            messageCleaned = false;
          }
          if (!messageCleaned) {
            throw StateError(
              'فشل رفع المرفق، وتعذر حذف رسالة الإرسال المؤقتة. الرسالة قد تكون ظاهرة بدون ملف؛ حدّث المحادثة وتواصل مع مسؤول النظام. السبب: $attachmentError',
            );
          }
          if (!storageCleaned) {
            throw StateError(
              'لم يتم إرسال الرسالة، وتم حذف سجلها، لكن تعذر تنظيف ملف التخزين المؤقت. الملف غير مرتبط برسالة ولا يظهر للمستخدمين.',
            );
          }
          throw StateError('لم يتم إرسال الرسالة لأن رفع المرفق فشل. الملف والرسالة المؤقتة تم تنظيفهما؛ جرّب الإرسال مرة أخرى.');
        }
      }
      if (mounted) {
        setState(() {
          _messages.removeWhere((item) => item['id'] == pendingId || item['id'] == message['id']);
          if (_uid == sendUid && _recipient == sendRecipient && _teamMode == sendTeamMode) {
            _messages.add(Map<String, dynamic>.from(message));
          }
          if (_selectedAttachment == file) {
            _selectedAttachment = null;
            _selectedAttachmentSize = null;
          }
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _messages.removeWhere((item) => item['id'] == pendingId);
          if (_uid == sendUid &&
              _recipient == sendRecipient &&
              _teamMode == sendTeamMode &&
              _composer.text.isEmpty) {
            _composer.text = typedBody;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_chatError(error))),
        );
      }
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
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(codexText(context, 'مركز المحادثات'), style: TextStyle(fontWeight: FontWeight.w900)),
            Text(codexText(context, 'رسائل الفريق المباشرة'), style: TextStyle(fontSize: 11)),
          ]),
          actions: [
            if (_totalUnread > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 4),
                child: Text('${codexText(context, 'غير مقروء')}: $_totalUnread', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              ),
            IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded), tooltip: codexText(context, 'تحديث')),
            const SizedBox(width: 8),
          ],
        ),
        body: _loading
            ? const CodexLoadingSkeleton()
            : _error != null
                ? Center(child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.cloud_off_rounded, size: 44, color: Colors.orange),
                      const SizedBox(height: 12),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: Text(codexText(context, 'إعادة المحاولة'))),
                    ]),
                  ))
                : Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(children: [
                      _ChatHero(unreadCount: _totalUnread, contactCount: _contacts.length),
                      const SizedBox(height: 12),
                      if (canAnnounce)
                        SwitchListTile(
                          value: _teamMode,
                          onChanged: (v) async {
                            setState(() {
                              _teamMode = v;
                              _selectedAttachment = null;
                              _selectedAttachmentSize = null;
                              _messages.clear();
                              _attachmentsByMessage.clear();
                              _hasOlderMessages = false;
                              _messageOffset = 0;
                            });
                            await _refreshConversation();
                          },
                          title: Text(codexText(context, 'إعلان للفريق كله'), style: TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(codexText(context, 'متاح لأصحاب صلاحية الإعلان')),
                          secondary: const Icon(Icons.campaign_outlined),
                        ),
                      if (!_teamMode)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(children: [
                            TextField(
                              controller: _contactSearch,
                              decoration: InputDecoration(
                                hintText: codexText(context, 'ابحث عن عضو الفريق'),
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
                                  labelText: codexText(context, 'المحادثة مع'),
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
                                          Text((c['full_name'] as String?) ?? (c['username'] as String?) ?? codexText(context, 'عضو الفريق')),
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
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withOpacity(.10),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    _teamMode ? Icons.groups_rounded : Icons.person_rounded,
                                    color: theme.colorScheme.primary,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(_conversationName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                                    Text(
                                      _teamMode ? 'محادثة جماعية للفريق' : 'محادثة مباشرة',
                                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                                    ),
                                  ],
                                )),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withOpacity(.08),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    messages.length.toString() + ' رسالة',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ]),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                              child: TextField(
                                controller: _messageSearch,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText: codexText(context, 'ابحث داخل رسائل المحادثة الحالية'),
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
                            if(_hasOlderMessages)Padding(
                              padding:const EdgeInsets.symmetric(horizontal:12,vertical:6),
                              child:Center(child:OutlinedButton.icon(
                                onPressed:_loadingOlderMessages?null:_loadOlderMessages,
                                icon:_loadingOlderMessages
                                  ?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2))
                                  :const Icon(Icons.history),
                                label:Text(_loadingOlderMessages ? codexText(context, 'جاري تحميل الرسائل') : codexText(context, 'تحميل رسائل أقدم')),
                              )),
                            ),
                            if(_unreadCountsMayBeTruncated)Padding(padding:EdgeInsets.symmetric(horizontal:12,vertical:4),child:Text(codexText(context, 'قد يكون عدّاد الرسائل غير المقروءة جزئيًا؛ تم بلوغ حد قراءة 5,000 رسالة.'),style:TextStyle(fontSize:11,color:Colors.orange))),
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
                                                Text(mine ? codexText(context, 'أنت') : _senderName(m['sender_uid'] as String?), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : theme.colorScheme.primary)),
                                              Text(m['body'] as String? ?? '', style: TextStyle(color: mine ? Colors.white : theme.colorScheme.onSurface, height: 1.5)),
                                              for (final attachment in (_attachmentsByMessage[m['id']] ?? []))
                                                Padding(
                                                  padding: const EdgeInsets.only(top: 6),
                                                  child: InkWell(
                                                    onTap: () => _openAttachment(attachment),
                                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                                      Icon(Icons.attach_file_rounded, size: 16, color: mine ? Colors.white : theme.colorScheme.primary),
                                                      const SizedBox(width: 5),
                                                      Flexible(child: Text(
                                                        attachment['file_name']?.toString() ?? 'ملف مرفق',
                                                        style: TextStyle(
                                                          color: mine ? Colors.white : theme.colorScheme.primary,
                                                          decoration: TextDecoration.underline,
                                                          fontSize: 12,
                                                        ),
                                                      )),
                                                    ]),
                                                  ),
                                                ),
                                              const SizedBox(height: 4),
                                              Row(mainAxisSize: MainAxisSize.min, children: [
                                                Text(time, style: TextStyle(fontSize: 9, color: mine ? Colors.white70 : theme.colorScheme.onSurfaceVariant)),
                                                if (mine && !_teamMode) ...[
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    m['pending'] == true
                                                        ? codexText(context, 'جاري الإرسال...')
                                                        : (m['read_at'] == null
                                                            ? codexText(context, 'تم الإرسال')
                                                            : codexText(context, 'تمت القراءة')),
                                                    style: TextStyle(fontSize: 9, color: mine ? Colors.white70 : theme.colorScheme.onSurfaceVariant),
                                                  ),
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_selectedAttachment != null)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(children: [
                                        const Icon(Icons.attach_file_rounded, size: 18),
                                        const SizedBox(width: 7),
                                        Expanded(child: Text(_selectedAttachment!.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                        if (_selectedAttachmentSize != null) Text('${(_selectedAttachmentSize! / 1024 / 1024).toStringAsFixed(1)} MB'),
                                        TextButton(
                                          onPressed: _sending ? null : () => setState(() { _selectedAttachment = null; _selectedAttachmentSize = null; }),
                                          child: Text(codexText(context, 'إزالة')),
                                        ),
                                      ]),
                                    ),
                                  Row(children: [
                                    IconButton(
                                      tooltip: codexText(context, 'إرفاق ملف'),
                                      onPressed: _sending ? null : _pickAttachment,
                                      icon: const Icon(Icons.attach_file_rounded),
                                    ),
                                    Expanded(child: TextField(
                                  controller: _composer,
                                  minLines: 1,
                                  maxLines: 4,
                                  decoration: InputDecoration(
                                    hintText: _teamMode ? codexText(context, 'اكتب إعلان الفريق...') : codexText(context, 'اكتب رسالتك...'),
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
                                ],
                              ),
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


class _ChatHero extends StatelessWidget {
  const _ChatHero({required this.unreadCount, required this.contactCount});
  final int unreadCount;
  final int contactCount;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(19),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF080A0F)]),
      boxShadow: [BoxShadow(color: const Color(0xFF2563EB).withOpacity(.14), blurRadius: 22, offset: const Offset(0, 9))],
    ),
    child: Row(children: [
      Container(width: 48, height: 48, decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white.withOpacity(.18))), child: const Icon(Icons.forum_rounded, color: Colors.white, size: 25)),
      const SizedBox(width: 13),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('CODEX TEAM COMMUNICATION', style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 9, letterSpacing: 1.25, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(codexText(context, 'مركز المحادثات'), style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text('${contactCount} ${codexText(context, 'عضو متاح')} · ${unreadCount} ${codexText(context, 'رسالة غير مقروءة')}', style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, fontWeight: FontWeight.w600)),
      ])),
      const Icon(Icons.hub_rounded, color: Color(0xFFBBD0FF), size: 25),
    ]),
  );
}
