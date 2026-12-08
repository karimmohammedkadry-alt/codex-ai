import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../data/chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) throw StateError('Supabase is not configured.');
  return ChatRepository(client);
});

final chatMessagesProvider = FutureProvider.autoDispose<List<ChatMessage>>(
  (ref) => ref.watch(chatRepositoryProvider).listMessages(),
);

final chatRecipientsProvider = FutureProvider.autoDispose<List<ChatRecipient>>(
  (ref) => ref.watch(chatRepositoryProvider).listRecipients(),
);
