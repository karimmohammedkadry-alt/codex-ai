import 'package:flutter/material.dart';

/// Chat workspace shell. Live messaging is intentionally not simulated:
/// it needs a secured messages/conversations backend before messages are shown.
class ChatPage extends StatelessWidget {
  const ChatPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('مركز المحادثات'), actions: [
          IconButton(onPressed: () {}, tooltip: 'بحث', icon: const Icon(Icons.search_rounded)),
          const SizedBox(width: 8),
        ]),
        body: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          return Padding(
            padding: EdgeInsets.all(wide ? 24 : 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF102A56), Color(0xFF1767D8), Color(0xFF12A4D8)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(children: [
                  Container(width: 52, height: 52, decoration: BoxDecoration(color: Colors.white.withOpacity(.16), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.forum_rounded, color: Colors.white, size: 27)),
                  const SizedBox(width: 14),
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('كل تواصل فريقك في مكان واحد', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    SizedBox(height: 5),
                    Text('محادثات داخلية، مجموعات عمل، ومتابعة مرتبطة بالمهام والعملاء.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 12, height: 1.5)),
                  ])),
                ]),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: Text('المحادثات', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7), decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.08), borderRadius: BorderRadius.circular(20)), child: const Text('CHAT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1))),
              ]),
              const SizedBox(height: 12),
              Expanded(child: Container(
                decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: theme.dividerColor.withOpacity(.65))),
                child: Center(child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Padding(padding: const EdgeInsets.all(26), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 76, height: 76, decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.09), shape: BoxShape.circle), child: Icon(Icons.chat_bubble_outline_rounded, size: 36, color: theme.colorScheme.primary)),
                    const SizedBox(height: 18),
                    const Text('مساحة المحادثات جاهزة للتوصيل', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text('لم يتم توصيل خدمة الرسائل بقاعدة البيانات بعد. لن نعرض محادثات وهمية أو نرسل رسائل غير محفوظة.', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.6)),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(onPressed: null, icon: const Icon(Icons.lock_outline), label: const Text('بانتظار تفعيل خدمة المحادثات')),
                  ])),
                )),
              )),
            ]),
          );
        }),
      ),
    );
  }
}
