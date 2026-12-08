import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';

class KnowledgeBasePage extends ConsumerStatefulWidget {
  const KnowledgeBasePage({super.key});
  @override
  ConsumerState<KnowledgeBasePage> createState() => _KnowledgeBasePageState();
}

class _KnowledgeBasePageState extends ConsumerState<KnowledgeBasePage> {
  late Future<List<Map<String, dynamic>>> _future;
  final _search = TextEditingController();
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _future = _load();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    final rows = await db.from('knowledge_articles')
        .select('id,title,slug,summary,content,category,visibility,status,author_uid,created_at,updated_at,published_at')
        .order('updated_at', ascending: false).limit(300);
    return rows.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  void _refresh() => setState(() => _future = _load());

  String _slug(String value) => value.trim().toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  Future<void> _edit([Map<String, dynamic>? article]) async {
    final canManage = ref.read(accessPolicyProvider).valueOrNull?.allows(CodexPermission.manageKnowledge) ?? false;
    if (!canManage) return;
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _KnowledgeArticleDialog(article: article),
    );
    if (values == null || !mounted) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    try {
      if (article == null) {
        await db.from('knowledge_articles').insert({...values, 'author_uid': uid});
      } else {
        await db.from('knowledge_articles').update({
          ...values,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', article['id']);
      }
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(article == null ? 'تم حفظ المقال' : 'تم تحديث المقال')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر حفظ المقال: $error')),
        );
      }
    }
  }

  Future<void> _setStatus(Map<String, dynamic> article, String status) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final update = <String, dynamic>{
        'status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (status == 'published') {
        update['published_at'] = DateTime.now().toUtc().toIso8601String();
      } else if (status == 'draft') {
        update['published_at'] = null;
      }
      await db.from('knowledge_articles').update(update).eq('id', article['id']);
      _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تغيير حالة المقال: $error')),
        );
      }
    }
  }

  void _openArticle(Map<String, dynamic> article, bool canManage) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(article['title'] as String? ?? 'مقال'),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if ((article['summary'] as String? ?? '').isNotEmpty)
                    Text(article['summary'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  SelectableText(article['content'] as String? ?? ''),
                ],
              ),
            ),
          ),
          actions: [
            if (canManage)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _edit(article);
                },
                icon: const Icon(Icons.edit_outlined),
                label: const Text('تعديل'),
              ),
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(accessPolicyProvider).valueOrNull;
    final canManage = policy?.allows(CodexPermission.manageKnowledge) ?? false;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('قاعدة المعرفة'),
          actions: [
            IconButton(onPressed: _refresh, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
          ],
        ),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('مقال جديد'),
              )
            : null,
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.menu_book_outlined, size: 42),
                  const Text('تعذر تحميل قاعدة المعرفة'),
                  Text('${snapshot.error}', textAlign: TextAlign.center),
                  TextButton(onPressed: _refresh, child: const Text('إعادة المحاولة')),
                ]),
              ));
            }
            final all = snapshot.data ?? [];
            final visible = all.where((article) {
              final status = article['status'] as String? ?? 'draft';
              final matchesFilter = _filter == 'all' || status == _filter;
              final query = _search.text.trim().toLowerCase();
              final matchesSearch = query.isEmpty ||
                  (article['title'] as String? ?? '').toLowerCase().contains(query) ||
                  (article['summary'] as String? ?? '').toLowerCase().contains(query) ||
                  (article['content'] as String? ?? '').toLowerCase().contains(query) ||
                  (article['category'] as String? ?? '').toLowerCase().contains(query);
              return matchesFilter && matchesSearch;
            }).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF08172E), Color(0xFF174987), Color(0xFF087FC3)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('معرفة CODEX في مكان واحد', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                      SizedBox(height: 6),
                      Text('إجراءات التشغيل، أدلة العمل، الحلول المتكررة، ومعايير الجودة.', style: TextStyle(color: Color(0xFFDCEBFF), fontSize: 11)),
                    ])),
                    Icon(Icons.menu_book_rounded, color: Colors.white, size: 38),
                  ]),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: 'ابحث في العناوين والمحتوى والتصنيفات',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.text.isEmpty ? null : IconButton(
                      onPressed: () => _search.clear(),
                      icon: const Icon(Icons.close),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _filterChip('all', 'الكل'),
                    _filterChip('published', 'منشور'),
                    if (canManage) _filterChip('draft', 'مسودات'),
                    if (canManage) _filterChip('archived', 'مؤرشف'),
                  ]),
                ),
                const SizedBox(height: 12),
                if (visible.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(child: Text('لا توجد مقالات مطابقة. ابدأ بإضافة دليل العمل الأول.')),
                  )
                else
                  for (final article in visible)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        leading: CircleAvatar(child: Icon(_categoryIcon(article['category'] as String?))),
                        title: Text(article['title'] as String? ?? 'بدون عنوان', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            [
                              if ((article['category'] as String? ?? '').isNotEmpty) article['category'] as String,
                              _statusLabel(article['status'] as String?),
                              if (article['visibility'] == 'owner_admin') 'للمالك والمدير فقط',
                              if ((article['summary'] as String? ?? '').isNotEmpty) article['summary'] as String,
                            ].join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        trailing: canManage
                            ? PopupMenuButton<String>(
                                onSelected: (value) {
                                  if (value == 'edit') _edit(article);
                                  if (value == 'publish') _setStatus(article, 'published');
                                  if (value == 'draft') _setStatus(article, 'draft');
                                  if (value == 'archive') _setStatus(article, 'archived');
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                                  if (article['status'] != 'published')
                                    const PopupMenuItem(value: 'publish', child: Text('نشر')),
                                  if (article['status'] != 'draft')
                                    const PopupMenuItem(value: 'draft', child: Text('إرجاع لمسودة')),
                                  if (article['status'] != 'archived')
                                    const PopupMenuItem(value: 'archive', child: Text('أرشفة')),
                                ],
                              )
                            : const Icon(Icons.chevron_left),
                        onTap: () => _openArticle(article, canManage),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _filterChip(String value, String label) => Padding(
    padding: const EdgeInsets.only(left: 6),
    child: ChoiceChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    ),
  );

  String _statusLabel(String? status) => switch (status) {
    'published' => 'منشور',
    'archived' => 'مؤرشف',
    _ => 'مسودة',
  };

  IconData _categoryIcon(String? category) => switch (category) {
    'إجراءات' => Icons.rule_folder_outlined,
    'تقني' => Icons.code_rounded,
    'مبيعات' => Icons.trending_up_rounded,
    'تسويق' => Icons.campaign_outlined,
    'جودة' => Icons.verified_outlined,
    _ => Icons.article_outlined,
  };
}

class _KnowledgeArticleDialog extends StatefulWidget {
  const _KnowledgeArticleDialog({this.article});
  final Map<String, dynamic>? article;

  @override
  State<_KnowledgeArticleDialog> createState() => _KnowledgeArticleDialogState();
}

class _KnowledgeArticleDialogState extends State<_KnowledgeArticleDialog> {
  late final TextEditingController _title;
  late final TextEditingController _summary;
  late final TextEditingController _content;
  late final TextEditingController _category;
  late String _visibility;

  @override
  void initState() {
    super.initState();
    final article = widget.article;
    _title = TextEditingController(text: article?['title'] as String? ?? '');
    _summary = TextEditingController(text: article?['summary'] as String? ?? '');
    _content = TextEditingController(text: article?['content'] as String? ?? '');
    _category = TextEditingController(text: article?['category'] as String? ?? 'عام');
    _visibility = article?['visibility'] as String? ?? 'team';
  }

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _content.dispose();
    _category.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: AlertDialog(
      title: Text(widget.article == null ? 'إضافة مقال للمعرفة الداخلية' : 'تعديل المقال'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _title, decoration: const InputDecoration(labelText: 'عنوان المقال *')),
            const SizedBox(height: 10),
            TextField(controller: _summary, maxLines: 2, decoration: const InputDecoration(labelText: 'ملخص مختصر')),
            const SizedBox(height: 10),
            TextField(controller: _category, decoration: const InputDecoration(labelText: 'التصنيف')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _visibility,
              decoration: const InputDecoration(labelText: 'مستوى الإتاحة'),
              items: const [
                DropdownMenuItem(value: 'team', child: Text('كل أعضاء الفريق بعد النشر')),
                DropdownMenuItem(value: 'owner_admin', child: Text('المالك والمدير فقط')),
              ],
              onChanged: (value) => setState(() => _visibility = value ?? 'team'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _content,
              minLines: 8,
              maxLines: 14,
              decoration: const InputDecoration(
                labelText: 'المحتوى *',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final title = _title.text.trim();
            final content = _content.text.trim();
            if (title.isEmpty || content.isEmpty) return;
            final slug = title.toLowerCase()
                .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), '-')
                .replaceAll(RegExp(r'^-+|-+$'), '');
            Navigator.pop(context, {
              'title': title,
              'slug': slug.isEmpty ? 'article-${DateTime.now().microsecondsSinceEpoch}' : slug,
              'summary': _summary.text.trim().isEmpty ? null : _summary.text.trim(),
              'content': content,
              'category': _category.text.trim().isEmpty ? 'عام' : _category.text.trim(),
              'visibility': _visibility,
            });
          },
          child: const Text('حفظ كمسودة'),
        ),
      ],
    ),
  );
}
