import 'package:flutter/material.dart';
import '../../../core/layout/responsive.dart';

class ChatWorkspacePage extends StatelessWidget {
  const ChatWorkspacePage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 760;
    final listPane = _ConversationList(colors: colors);
    final conversationPane = _ConversationUnavailable(colors: colors);
    return Scaffold(
      appBar: AppBar(title: const Text('التواصل الداخلي')),
      body: SafeArea(
        child: ResponsiveContent(child: wide
            ? Row(children: [SizedBox(width: width >= 1100 ? 340 : 280, child: listPane), VerticalDivider(width: 1, color: colors.outlineVariant), Expanded(child: conversationPane)])
            : Column(children: [SizedBox(height: width < 380 ? 220 : 250, child: listPane), Divider(height: 1, color: colors.outlineVariant), Expanded(child: conversationPane)]),
      )),
    );
  }
}

class _ConversationList extends StatelessWidget {
  const _ConversationList({required this.colors});
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('المحادثات', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      TextField(
        enabled: false,
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'البحث في المحادثات', border: OutlineInputBorder()),
      ),
      const SizedBox(height: 18),
      Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.forum_outlined, size: 38, color: colors.onSurfaceVariant),
        const SizedBox(height: 8),
        const Text('لا توجد محادثات متاحة'),
        const SizedBox(height: 4),
        Text('ستظهر محادثات الفريق بعد ربط خدمة الرسائل.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      ]))),
    ]),
  );
}

class _ConversationUnavailable extends StatelessWidget {
  const _ConversationUnavailable({required this.colors});
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(children: [
      const Spacer(),
      Icon(Icons.mark_chat_unread_outlined, size: 54, color: colors.primary),
      const SizedBox(height: 14),
      Text('مساحة المحادثة', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      const Text('اختر محادثة لعرض الرسائل والملفات ومعلومات الفريق.', textAlign: TextAlign.center),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: colors.surfaceContainer, borderRadius: BorderRadius.circular(14), border: Border.all(color: colors.outlineVariant)),
        child: const Row(children: [Icon(Icons.lock_outline), SizedBox(width: 10), Expanded(child: Text('الإرسال والاستقبال متوقفان حتى اكتمال ربط قاعدة الرسائل وRealtime وسياسات الوصول.'))]),
      ),
      const SizedBox(height: 16),
      TextField(enabled: false, decoration: const InputDecoration(hintText: 'الرسائل غير متاحة حاليًا', border: OutlineInputBorder(), suffixIcon: Icon(Icons.send_outlined))),
      const Spacer(),
    ]),
  );
}
