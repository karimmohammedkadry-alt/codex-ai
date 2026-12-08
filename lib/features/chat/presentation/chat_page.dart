import 'package:flutter/material.dart';

/// Messaging is intentionally read-only until the secured messages backend is ready.
class ChatPage extends StatelessWidget {
  const ChatPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('مركز المحادثات', style: TextStyle(fontWeight: FontWeight.w900)),
            Text('تواصل الفريق', style: TextStyle(fontSize: 11, fontWeight: FontWeight.normal)),
          ]),
          actions: [IconButton(onPressed: null, tooltip: 'البحث سيتاح بعد ربط المحادثات', icon: const Icon(Icons.search_rounded)), const SizedBox(width: 8)],
        ),
        body: LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 850;
          return ListView(
            padding: EdgeInsets.all(wide ? 28 : 16),
            children: [
              Container(
                padding: EdgeInsets.all(wide ? 26 : 20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF08172E), Color(0xFF12458D), Color(0xFF078ACB)]),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [BoxShadow(color: const Color(0xFF1767D8).withOpacity(.14), blurRadius: 24, offset: const Offset(0, 10))],
                ),
                child: Row(children: [
                  Container(width: 54, height: 54, decoration: BoxDecoration(color: Colors.white.withOpacity(.14), borderRadius: BorderRadius.circular(17)), child: const Icon(Icons.forum_rounded, color: Colors.white, size: 28)),
                  const SizedBox(width: 15),
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('تواصل أسرع. فريق أكثر ترابطًا.', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                    SizedBox(height: 6),
                    Text('محادثات مباشرة، مجموعات الأقسام، ومشاركة الملفات داخل مساحة CODEX.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 12, height: 1.6)),
                  ])),
                  if (wide) const SizedBox(width: 12),
                  if (wide) const Icon(Icons.mark_chat_unread_rounded, color: Colors.white70, size: 42),
                ]),
              ),
              const SizedBox(height: 20),
              Wrap(spacing: 10, runSpacing: 10, children: const [
                _ChatCapability(icon: Icons.person_outline, title: 'محادثات فردية', subtitle: 'بين أعضاء الفريق'),
                _ChatCapability(icon: Icons.groups_outlined, title: 'مجموعات الأقسام', subtitle: 'مساحات حسب الفريق'),
                _ChatCapability(icon: Icons.attach_file_rounded, title: 'مشاركة الملفات', subtitle: 'مرفقات مرتبطة بالعمل'),
              ]),
              const SizedBox(height: 22),
              Container(
                constraints: const BoxConstraints(minHeight: 340),
                padding: EdgeInsets.all(wide ? 30 : 20),
                decoration: BoxDecoration(color: theme.colorScheme.surface.withOpacity(dark ? .92 : .96), borderRadius: BorderRadius.circular(26), border: Border.all(color: theme.dividerColor.withOpacity(.6)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(dark ? .12 : .035), blurRadius: 24, offset: const Offset(0, 10))]),
                child: Center(child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 88, height: 88, decoration: BoxDecoration(color: theme.colorScheme.primary.withOpacity(.09), shape: BoxShape.circle), child: Icon(Icons.forum_outlined, size: 42, color: theme.colorScheme.primary)),
                    const SizedBox(height: 16),
                    const Text('مساحة المحادثات', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text('واجهة المحادثات لم يتم توصيلها بعد. جدول الرسائل موجود في قاعدة البيانات، لكن إرسال واستقبال الرسائل داخل التطبيق لم يُفعّل بعد.', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.65)),
                    const SizedBox(height: 16),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9), decoration: BoxDecoration(color: Colors.orange.withOpacity(.10), borderRadius: BorderRadius.circular(30)), child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.construction_outlined, size: 16, color: Color(0xFFB7791F)), SizedBox(width: 7),
                      Text('واجهة المحادثات غير مفعّلة', style: TextStyle(color: Color(0xFF9A6700), fontSize: 11, fontWeight: FontWeight.w800)),
                    ])),
                  ]),
                )),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _ChatCapability extends StatelessWidget {
  const _ChatCapability({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Container(
    width: 205, padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface.withOpacity(.92), borderRadius: BorderRadius.circular(16), border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.6))),
    child: Row(children: [
      Container(width: 38, height: 38, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withOpacity(.09), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20)),
      const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        const SizedBox(height: 3), Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10)),
      ])),
    ]),
  );
}
