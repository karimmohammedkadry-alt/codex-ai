import 'package:flutter_test/flutter_test.dart';
import 'package:codex_system/features/chat/data/chat_repository.dart';

void main() {
  group('Chat data models', () {
    test('parses a direct message from Supabase', () {
      final message = ChatMessage.fromMap({
        'id': 'message-1',
        'sender_uid': 'sender-1',
        'recipient_uid': 'recipient-1',
        'team_wide': false,
        'subject': null,
        'body': 'متابعة العميل',
        'created_at': '2026-12-08T10:00:00.000Z',
        'read_at': null,
      });

      expect(message.id, 'message-1');
      expect(message.senderUid, 'sender-1');
      expect(message.recipientUid, 'recipient-1');
      expect(message.teamWide, isFalse);
      expect(message.body, 'متابعة العميل');
      expect(message.readAt, isNull);
    });

    test('parses a team announcement and read timestamp', () {
      final message = ChatMessage.fromMap({
        'id': 'message-2',
        'sender_uid': 'sender-1',
        'recipient_uid': null,
        'team_wide': true,
        'subject': 'تنبيه',
        'body': 'اجتماع الفريق',
        'created_at': '2026-12-08T10:00:00.000Z',
        'read_at': '2026-12-08T10:05:00.000Z',
      });

      expect(message.teamWide, isTrue);
      expect(message.recipientUid, isNull);
      expect(message.subject, 'تنبيه');
      expect(message.readAt, isNotNull);
    });

    test('parses recipient directory entries', () {
      final recipient = ChatRecipient.fromMap({
        'firebase_uid': 'member-2',
        'full_name': 'موظف CODEX',
        'username': 'codex.member',
        'role': 'member',
      });

      expect(recipient.uid, 'member-2');
      expect(recipient.fullName, 'موظف CODEX');
      expect(recipient.username, 'codex.member');
      expect(recipient.role, 'member');
    });
  });
}
