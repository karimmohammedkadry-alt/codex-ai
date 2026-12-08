import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../data/chat_repository.dart';
import 'chat_providers.dart';

class ChatWorkspacePage extends ConsumerStatefulWidget {
  const ChatWorkspacePage({super.key});

  @override
  ConsumerState<ChatWorkspacePage> createState() => _ChatWorkspacePageState();
}

class _ChatWorkspacePageState extends ConsumerState<ChatWorkspacePage> {
  final _messageController = TextEditingController();
  String? _recipientUid;
  bool _teamWide = false;
  bool _sending = false;
  bool _didChooseDefault = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(chatMessagesProvider);
    ref.invalidate(chatRecipientsProvider);
    try {
      await ref.read(chatMessagesProvider.future);
      await ref.read(chatRecipientsProvider.future);
    } catch (_) {
      // The providers expose the actual error state to the page.
    }
  }

  Future<void> _markRead(ChatMessage message) async {
    try {
      await ref.read(chatRepositoryProvider).markAsRead(message.id);
      ref.invalidate(chatMessagesProvider);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث حالة الرسالة: $error')),
        );
      }
    }
  }

  Future<void> _send({required bool canBroadcast}) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final repository = ref.read(chatRepositoryProvider);
      if (_teamWide) {
        if (!canBroadcast) throw StateError('لا تملك صلاحية إرسال إعلان للفريق.');
        await repository.sendTeamAnnouncement(body: _messageController.text);
      } else {
        final recipient = _recipientUid;
        if (recipient == null) throw StateError('اختر مستلم الرسالة أولاً.');
        await repository.sendDirectMessage(
          recipientUid: recipient,
          body: _messageController.text,
        );
      }
      _messageController.clear();
      ref.invalidate(chatMessagesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال الرسالة وحفظها في قاعدة البيانات.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إرسال الرسالة: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(chatMessagesProvider);
    final recipients = ref.watch(chatRecipientsProvider);
    final policy = ref.watch(accessPolicyProvider);
    final currentUid = ref.watch(sessionUserProvider).valueOrNull?.id;
    final canBroadcast =
        policy.valueOrNull?.allows(CodexPermission.announceTeam) == true;
    final colors = Theme.of(context).colorScheme;

    final recipientItems = recipients.valueOrNull ?? const <ChatRecipient>[];
    if (!_didChooseDefault && recipientItems.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_didChooseDefault && _recipientUid == null) {
          setState(() {
            _recipientUid = recipientItems.first.uid;
            _didChooseDefault = true;
          });
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('التواصل الداخلي'),
        actions: [
          IconButton(
            tooltip: 'تحديث الرسائل والأعضاء',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContent(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final composer = _ComposerPanel(
                recipients: recipientItems,
                recipientsLoading: recipients.isLoading,
                recipientsError: recipients.hasError,
                selectedRecipientUid: recipientItems.any((r) => r.uid == _recipientUid)
                    ? _recipientUid
                    : null,
                teamWide: _teamWide,
                canBroadcast: canBroadcast,
                sending: _sending,
                controller: _messageController,
                onRecipientChanged: (value) => setState(() => _recipientUid = value),
                onTeamWideChanged: (value) => setState(() => _teamWide = value),
                onSend: () => _send(canBroadcast: canBroadcast),
              );

              final messageList = messages.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _ErrorState(
                  message: 'تعذر تحميل الرسائل من قاعدة البيانات.',
                  onRetry: _refresh,
                ),
                data: (items) => items.isEmpty
                    ? const _EmptyMessages()
                    : RefreshIndicator(
                        onRefresh: _refresh,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) => _MessageCard(
                            message: items[index],
                            currentUid: currentUid,
                            recipients: recipientItems,
                            onMarkRead: items[index].recipientUid == currentUid && items[index].readAt == null
                                ? () => _markRead(items[index])
                                : null,
                          ),
                        ),
                      ),
              );

              if (constraints.maxWidth >= 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: messageList),
                    VerticalDivider(width: 1, color: colors.outlineVariant),
                    SizedBox(width: 390, child: composer),
                  ],
                );
              }

              return Column(
                children: [
                  Expanded(child: messageList),
                  composer,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ComposerPanel extends StatelessWidget {
  const _ComposerPanel({
    required this.recipients,
    required this.recipientsLoading,
    required this.recipientsError,
    required this.selectedRecipientUid,
    required this.teamWide,
    required this.canBroadcast,
    required this.sending,
    required this.controller,
    required this.onRecipientChanged,
    required this.onTeamWideChanged,
    required this.onSend,
  });

  final List<ChatRecipient> recipients;
  final bool recipientsLoading;
  final bool recipientsError;
  final String? selectedRecipientUid;
  final bool teamWide;
  final bool canBroadcast;
  final bool sending;
  final TextEditingController controller;
  final ValueChanged<String?> onRecipientChanged;
  final ValueChanged<bool> onTeamWideChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.all(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('رسالة جديدة', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              if (canBroadcast)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('إعلان للفريق'),
                  value: teamWide,
                  onChanged: sending ? null : onTeamWideChanged,
                ),
              if (!teamWide)
                if (recipientsLoading)
                  const LinearProgressIndicator()
                else if (recipientsError)
                  const Text('تعذر تحميل أعضاء الفريق. حدّث الصفحة وحاول مرة أخرى.')
                else if (recipients.isEmpty)
                  const Text('لا يوجد أعضاء نشطون آخرون لاستقبال رسالة.')
                else
                  DropdownButtonFormField<String>(
                    value: selectedRecipientUid,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'إرسال إلى',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    items: [
                      for (final recipient in recipients)
                        DropdownMenuItem(
                          value: recipient.uid,
                          child: Text(recipient.fullName, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: sending ? null : onRecipientChanged,
                  ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                enabled: !sending && (teamWide ? canBroadcast : recipients.isNotEmpty),
                minLines: 2,
                maxLines: 4,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  hintText: 'اكتب رسالتك...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: sending ||
                        (teamWide ? !canBroadcast : recipients.isEmpty)
                    ? null
                    : onSend,
                icon: sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_outlined),
                label: Text(sending ? 'جارٍ الإرسال...' : 'إرسال الرسالة'),
              ),
              const SizedBox(height: 6),
              Text(
                'الرسائل محفوظة على Supabase. التحديث الفوري غير مفعّل بعد؛ استخدم زر التحديث لجلب الرسائل الجديدة.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.message,
    required this.currentUid,
    required this.recipients,
    required this.onMarkRead,
  });

  final ChatMessage message;
  final String? currentUid;
  final List<ChatRecipient> recipients;
  final VoidCallback? onMarkRead;

  @override
  Widget build(BuildContext context) {
    final outgoing = message.senderUid == currentUid;
    String nameFor(String? uid, String fallback) {
      for (final user in recipients) {
        if (user.uid == uid) return user.fullName;
      }
      return fallback;
    }
    final sender = outgoing ? 'أنت' : nameFor(message.senderUid, 'عضو في الفريق');
    final recipient = message.teamWide
        ? 'إعلان للفريق'
        : message.recipientUid == currentUid
            ? 'إليك'
            : nameFor(message.recipientUid, 'مستلم الرسالة');
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  child: Icon(outgoing ? Icons.north_east : Icons.south_west, size: 17),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    sender,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${message.createdAt.day}/${message.createdAt.month}/${message.createdAt.year}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(message.body),
            const SizedBox(height: 8),
            Row(
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(recipient),
                  backgroundColor: colors.surfaceContainerHighest,
                ),
                const Spacer(),
                if (onMarkRead != null)
                  TextButton.icon(
                    onPressed: onMarkRead,
                    icon: const Icon(Icons.mark_email_read_outlined, size: 17),
                    label: const Text('تحديد كمقروءة'),
                  )
                else if (message.readAt != null && !outgoing)
                  const Icon(Icons.done_all, size: 18),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyMessages extends StatelessWidget {
  const _EmptyMessages();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.forum_outlined, size: 54, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              const Text('لا توجد رسائل حتى الآن', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('ابدأ بإرسال رسالة لعضو من الفريق.', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 44),
              const SizedBox(height: 10),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
}
