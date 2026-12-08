import 'package:supabase_flutter/supabase_flutter.dart';

class ChatRecipient {
  const ChatRecipient({
    required this.uid,
    required this.fullName,
    required this.role,
    this.username,
  });

  final String uid;
  final String fullName;
  final String role;
  final String? username;

  factory ChatRecipient.fromMap(Map<String, dynamic> map) => ChatRecipient(
        uid: map['firebase_uid'] as String,
        fullName: map['full_name'] as String? ?? '—',
        role: map['role'] as String? ?? 'member',
        username: map['username'] as String?,
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderUid,
    required this.body,
    required this.createdAt,
    this.recipientUid,
    this.subject,
    this.teamWide = false,
    this.readAt,
  });

  final String id;
  final String senderUid;
  final String? recipientUid;
  final String? subject;
  final String body;
  final bool teamWide;
  final DateTime createdAt;
  final DateTime? readAt;

  factory ChatMessage.fromMap(Map<String, dynamic> map) => ChatMessage(
        id: map['id'] as String,
        senderUid: map['sender_uid'] as String,
        recipientUid: map['recipient_uid'] as String?,
        subject: map['subject'] as String?,
        body: map['body'] as String,
        teamWide: map['team_wide'] as bool? ?? false,
        createdAt: DateTime.parse(map['created_at'] as String).toLocal(),
        readAt: map['read_at'] == null
            ? null
            : DateTime.parse(map['read_at'] as String).toLocal(),
      );
}

class ChatRepository {
  ChatRepository(this._client);

  final SupabaseClient _client;

  String? get _currentUid => _client.auth.currentUser?.id;

  Future<List<ChatRecipient>> listRecipients() async {
    final uid = _currentUid;
    if (uid == null) throw StateError('يجب تسجيل الدخول لعرض أعضاء الفريق.');

    final rows = await _client
        .from('app_users')
        .select('firebase_uid,full_name,username,role')
        .eq('is_active', true)
        .neq('firebase_uid', uid)
        .order('full_name');

    return rows.map((row) => ChatRecipient.fromMap(row)).toList();
  }

  Future<List<ChatMessage>> listMessages() async {
    if (_currentUid == null) {
      throw StateError('يجب تسجيل الدخول لعرض الرسائل.');
    }

    final rows = await _client
        .from('internal_messages')
        .select('id,sender_uid,recipient_uid,team_wide,subject,body,created_at,read_at')
        .order('created_at', ascending: false)
        .limit(100);

    return rows.reversed.map((row) => ChatMessage.fromMap(row)).toList(growable: false);
  }

  Future<void> markAsRead(String messageId) async {
    final uid = _currentUid;
    if (uid == null) throw StateError('يجب تسجيل الدخول أولاً.');
    final updated = await _client.from('internal_messages').update({
      'read_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', messageId).eq('recipient_uid', uid).select('id').maybeSingle();
    if (updated == null) {
      throw StateError('الرسالة غير متاحة أو لا تملك صلاحية تحديثها.');
    }
  }

  Future<void> sendDirectMessage({
    required String recipientUid,
    required String body,
  }) async {
    final senderUid = _currentUid;
    final message = body.trim();
    if (senderUid == null) throw StateError('يجب تسجيل الدخول لإرسال رسالة.');
    if (recipientUid.isEmpty || recipientUid == senderUid) {
      throw ArgumentError('اختر عضوًا آخر من الفريق.');
    }
    if (message.isEmpty) throw ArgumentError('اكتب محتوى الرسالة أولاً.');

    await _client.from('internal_messages').insert({
      'sender_uid': senderUid,
      'recipient_uid': recipientUid,
      'team_wide': false,
      'body': message,
    });
  }

  Future<void> sendTeamAnnouncement({required String body}) async {
    final senderUid = _currentUid;
    final message = body.trim();
    if (senderUid == null) throw StateError('يجب تسجيل الدخول لإرسال رسالة.');
    if (message.isEmpty) throw ArgumentError('اكتب محتوى الرسالة أولاً.');

    await _client.from('internal_messages').insert({
      'sender_uid': senderUid,
      'recipient_uid': null,
      'team_wide': true,
      'body': message,
    });
  }
}
