import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:storage_client/storage_client.dart';
import '../../../core/localization/codex_localization.dart';
import '../../../core/widgets/codex_loading_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';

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
    if (db == null) throw StateError(codexText(context, 'Supabase غير متصل'));

    // Fetch in stable, bounded pages so the knowledge base is not silently
    // truncated at the previous 300-article limit. The ID tie-breaker keeps
    // pagination deterministic when multiple articles share updated_at.
    const pageSize = 300;
    var offset = 0;
    final articles = <Map<String, dynamic>>[];

    while (true) {
      final rows = await db
          .from('knowledge_articles')
          .select(
            'id,title,slug,summary,content,category,visibility,status,author_uid,created_at,updated_at,published_at,article_type,tags,related_entity_type,related_entity_id,review_due_at,version,submitted_by_uid,submitted_at,reviewed_by_uid,reviewed_at,review_comment',
          )
          .order('updated_at', ascending: false)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);

      articles.addAll(rows.map((row) => Map<String, dynamic>.from(row)));
      if (rows.length < pageSize) break;
      offset += pageSize;
    }

    return articles;
  }

  void _refresh() => setState(() => _future = _load());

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
        await db.from('knowledge_articles')
            .insert({...values, 'author_uid': uid})
            .select('id')
            .single();
      } else {
        final updated = await db.from('knowledge_articles').update({
          ...values,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', article['id']).select('id').maybeSingle();
        if (updated == null) {
          throw StateError('Knowledge article was not updated; it may no longer exist or access was denied.');
        }
      }
      _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, article == null ? 'تم حفظ المقال' : 'تم تحديث المقال'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(codexText(context, 'تعذر حفظ المقال. راجع البيانات والصلاحيات وحاول مرة أخرى.'))),
        );
      }
    }
  }

  Future<void> _submitForReview(Map<String, dynamic> article) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(codexText(context, 'إرسال المقال للمراجعة')),
        content: Text(codexText(context, 'بعد الإرسال، مش هيظهر المقال للفريق قبل اعتماد مراجع له.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(codexText(context, 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(codexText(context, 'إرسال للمراجعة'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.rpc('submit_knowledge_article_for_review', params: {
        'p_article_id': article['id'],
      });
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تم إرسال المقال للمراجعة.'))),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر إرسال المقال. تأكد أنه مسودة وأن لديك صلاحية إدارة المعرفة.'))),
      );
    }
  }

  Future<String?> _askReviewComment() async {
    final controller = TextEditingController();
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(codexText(context, 'سبب رفض المقال')),
          content: TextField(
            controller: controller,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: codexText(context, 'سبب الرفض *'),
              errorText: error,
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إلغاء'))),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) {
                  setDialogState(() => error = codexText(context, 'سبب الرفض مطلوب.'));
                  return;
                }
                Navigator.pop(dialogContext, controller.text.trim());
              },
              child: Text(codexText(context, 'تأكيد الرفض')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _reviewArticle(Map<String, dynamic> article, String decision) async {
    String? comment;
    if (decision == 'rejected') {
      comment = await _askReviewComment();
      if (comment == null) return;
    }
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.rpc('review_knowledge_article', params: {
        'p_article_id': article['id'],
        'p_decision': decision,
        'p_comment': comment,
      });
      _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, switch (decision) {
          'approved' => 'تم اعتماد المقال ونشره.',
          'rejected' => 'تم رفض المقال وإعادته لمسودة.',
          'archived' => 'تمت أرشفة المقال.',
          _ => 'تم إرجاع المقال لمسودة.',
        }))),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(codexText(context, 'تعذر تنفيذ انتقال الحالة. راجع صلاحياتك وحالة المقال الحالية.'))),
      );
    }
  }

  Future<void> _showHistory(Map<String, dynamic> article) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final rows = await db.from('knowledge_article_revisions')
        .select('version,title,summary,content,category,article_type,tags,changed_by_uid,changed_at')
        .eq('article_id', article['id'])
        .order('version', ascending: false)
        .limit(20);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: Directionality.of(context),
          child: AlertDialog(
            title: Text(codexText(context, 'سجل إصدارات: ${article['title']}')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 700 ? MediaQuery.sizeOf(context).width * .88 : 620,
              child: rows.isEmpty
                ? Text(codexText(context, 'لا توجد تعديلات سابقة محفوظة. الإصدار الحالي هو أول إصدار.'))
                : ListView(shrinkWrap: true, children: [
                    for (final row in rows)
                      ExpansionTile(
                        title: Text(codexText(context, 'الإصدار ${row['version']} • ${row['changed_at']}')),
                        subtitle: Text('${row['title']} • ${row['category']}'),
                        children: [
                          if ((row['summary'] as String? ?? '').isNotEmpty)
                            Padding(padding: const EdgeInsets.all(8), child: Text(row['summary'] as String)),
                          Padding(padding: const EdgeInsets.all(8), child: SelectableText(row['content'] as String? ?? '')),
                        ],
                      ),
                  ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق')))],
          ),
        ),
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, 'تعذر تحميل سجل الإصدارات. حاول تحديث الصفحة.'))));
    }
  }

  Future<List<Map<String, dynamic>>> _loadArticleAttachments(String articleId) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('قاعدة البيانات غير متصلة');
    final rows = await db.from('knowledge_article_attachments')
        .select('id,article_id,file_name,storage_path,mime_type,file_size_bytes,created_at')
        .eq('article_id', articleId)
        .order('created_at', ascending: false)
        .order('id', ascending: true);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> _manageAttachments(
    Map<String, dynamic> article,
    bool canManage,
  ) async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    final articleId = article['id'].toString();
    var future = _loadArticleAttachments(articleId);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => Directionality(
          textDirection: Directionality.of(context),
          child: AlertDialog(
            title: Text(codexText(context, 'مرفقات المقال')),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width < 700
                  ? MediaQuery.sizeOf(context).width * .86
                  : 560,
              height: 360,
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(codexText(context, 'تعذر تحميل المرفقات. تحقق من صلاحيات المقال والاتصال.')),
                    );
                  }
                  final attachments = snapshot.data ?? const <Map<String, dynamic>>[];
                  if (attachments.isEmpty) {
                    return Center(child: Text(codexText(context, 'لا توجد مرفقات لهذا المقال.')));
                  }
                  return ListView.separated(
                    itemCount: attachments.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = attachments[index];
                      final size = ((item['file_size_bytes'] as num?)?.toInt() ?? 0);
                      final sizeLabel = size >= 1024 * 1024
                          ? '${(size / (1024 * 1024)).toStringAsFixed(1)} MB'
                          : '${(size / 1024).ceil()} KB';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.attach_file_rounded),
                        title: Text(item['file_name']?.toString() ?? codexText(context, 'ملف')),
                        subtitle: Text('$sizeLabel • ${item['mime_type'] ?? ''}'),
                        onTap: () async {
                          try {
                            final signedUrl = await db.storage
                                .from('codex-knowledge-files')
                                .createSignedUrl(item['storage_path'].toString(), 300);
                            final opened = await launchUrl(
                              Uri.parse(signedUrl),
                              mode: LaunchMode.externalApplication,
                            );
                            if (!opened && mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(codexText(context, 'تعذر فتح الملف على هذا الجهاز.'))),
                              );
                            }
                          } catch (error) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(codexText(context, 'تعذر إنشاء رابط آمن للمرفق. تحقق من صلاحيات الوصول.'))),
                              );
                            }
                          }
                        },
                        trailing: canManage
                            ? IconButton(
                                tooltip: codexText(context, 'حذف المرفق'),
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () async {
                                  final confirmed = await showDialog<bool>(
                                    context: dialogContext,
                                    builder: (confirmContext) => AlertDialog(
                                      title: Text(codexText(context, 'حذف المرفق؟')),
                                      content: Text(codexText(context, 'سيتم حذف الملف الخاص المرتبط بهذا المقال.')),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(confirmContext, false),
                                          child: Text(codexText(context, 'إلغاء')),
                                        ),
                                        FilledButton(
                                          onPressed: () => Navigator.pop(confirmContext, true),
                                          child: Text(codexText(context, 'حذف')),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true) return;
                                  try {
                                    await db.storage.from('codex-knowledge-files')
                                        .remove([item['storage_path'].toString()]);
                                    await db.from('knowledge_article_attachments')
                                        .delete().eq('id', item['id']);
                                    if (dialogContext.mounted) {
                                      setDialogState(() {
                                        future = _loadArticleAttachments(articleId);
                                      });
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(codexText(context, 'تعذر حذف المرفق. لم يتم تجاهل الخطأ؛ راجع الاتصال والصلاحيات.'))),
                                      );
                                    }
                                  }
                                },
                              )
                            : const Icon(Icons.open_in_new_rounded),
                      );
                    },
                  );
                },
              ),
            ),
            actions: [
              if (canManage)
                TextButton.icon(
                  onPressed: () async {
                    try {
                      final file = await FilePicker.pickFile(
                        type: FileType.custom,
                        allowedExtensions: ['pdf', 'doc', 'docx', 'xlsx', 'png', 'jpg', 'jpeg', 'webp', 'txt'],
                      );
                      if (file == null) return;
                      final bytes = await file.readAsBytes();
                      if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
                        throw StateError(codexText(context, 'الملف فارغ أو أكبر من 20 ميجابايت.'));
                      }
                      final ext = (file.extension ?? '').toLowerCase();
                      final mime = switch (ext) {
                        'pdf' => 'application/pdf',
                        'doc' => 'application/msword',
                        'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                        'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                        'png' => 'image/png',
                        'webp' => 'image/webp',
                        'txt' => 'text/plain',
                        _ => 'image/jpeg',
                      };
                      final rawName = file.name.split('/').last
                          .split(String.fromCharCode(92)).last;
                      final safeName = rawName
                          .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
                      final boundedName = safeName.length > 120
                          ? safeName.substring(safeName.length - 120)
                          : safeName;
                      final displayName = rawName.length > 255
                          ? rawName.substring(rawName.length - 255)
                          : rawName;
                      final storagePath = '$articleId/${generateUuidV4()}_$boundedName';
                      await db.storage.from('codex-knowledge-files').uploadBinary(
                        storagePath,
                        bytes,
                        fileOptions: FileOptions(contentType: mime, upsert: false),
                      );
                      try {
                        await db.from('knowledge_article_attachments').insert({
                          'article_id': articleId,
                          'file_name': displayName,
                          'storage_path': storagePath,
                          'mime_type': mime,
                          'file_size_bytes': bytes.length,
                          'uploaded_by_uid': db.auth.currentUser!.id,
                        });
                      } catch (_) {
                        await db.storage.from('codex-knowledge-files').remove([storagePath]);
                        rethrow;
                      }
                      if (dialogContext.mounted) {
                        setDialogState(() {
                          future = _loadArticleAttachments(articleId);
                        });
                      }
                    } catch (error) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(codexText(context, 'تعذر رفع المرفق. تحقق من النوع والحجم والصلاحيات وحاول مرة أخرى.'))),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(codexText(context, 'رفع مرفق')),
                ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(codexText(context, 'إغلاق')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openArticle(Map<String, dynamic> article, bool canManage) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: Directionality.of(context),
        child: AlertDialog(
          title: Text(article['title'] as String? ?? codexText(context, 'مقال')),
          content: SizedBox(
            width: MediaQuery.sizeOf(context).width < 700 ? MediaQuery.sizeOf(context).width * .88 : 620,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(codexText(context, 'النوع: ${_articleTypeLabel(article['article_type'] as String?)} • الإصدار: ${article['version'] ?? 1}')),
                  if ((article['tags'] as List? ?? []).isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 6), child: Text(codexText(context, 'الوسوم: ${(article['tags'] as List).join(', ')}'))),
                  if (article['related_entity_type'] != null)
                    Padding(padding: const EdgeInsets.only(top: 6), child: Text(codexText(context, 'مرتبط بـ: ${article['related_entity_type']} • ${article['related_entity_id']}'))),
                  if (article['review_due_at'] != null)
                    Padding(padding: const EdgeInsets.only(top: 6), child: Text(codexText(context, 'مراجعة مطلوبة قبل: ${article['review_due_at']}'))),
                  if ((article['summary'] as String? ?? '').isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 12), child: Text(article['summary'] as String, style: const TextStyle(fontWeight: FontWeight.w700))),
                  const SizedBox(height: 14),
                  SelectableText(article['content'] as String? ?? ''),
                ],
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () => _manageAttachments(article, canManage),
              icon: const Icon(Icons.attach_file_rounded),
              label: Text(codexText(context, 'المرفقات')),
            ),
            if (canManage)
              TextButton.icon(
                onPressed: () => _showHistory(article),
                icon: const Icon(Icons.history),
                label: Text(codexText(context, 'سجل الإصدارات')),
              ),
            if (canManage)
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _edit(article);
                },
                icon: const Icon(Icons.edit_outlined),
                label: Text(codexText(context, 'تعديل')),
              ),
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(codexText(context, 'إغلاق'))),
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
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(
          title: Text(codexText(context, 'قاعدة المعرفة')),
          actions: [
            IconButton(onPressed: _refresh, tooltip: codexText(context, 'تحديث'), icon: const Icon(Icons.refresh)),
          ],
        ),
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: Text(codexText(context, 'مقال جديد')),
              )
            : null,
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const CodexLoadingSkeleton();
            }
            if (snapshot.hasError) {
              return Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.menu_book_outlined, size: 42),
                  Text(codexText(context, 'تعذر تحميل قاعدة المعرفة')),
                  Text(codexText(context, 'تعذر تحميل المحتوى. تحقق من الاتصال والصلاحيات ثم حاول مرة أخرى.'), textAlign: TextAlign.center),
                  TextButton(onPressed: _refresh, child: Text(codexText(context, 'إعادة المحاولة'))),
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
                  (article['category'] as String? ?? '').toLowerCase().contains(query) ||
                  (article['article_type'] as String? ?? '').toLowerCase().contains(query) ||
                  ((article['tags'] as List? ?? []).join(' ')).toLowerCase().contains(query);
              return matchesFilter && matchesSearch;
            }).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                _ControlCenterHero(icon: Icons.menu_book_rounded, eyebrow: 'CODEX KNOWLEDGE', title: codexText(context, 'معرفة CODEX في مكان واحد'), subtitle: codexText(context, 'إجراءات التشغيل، أدلة العمل، الحلول المتكررة، ومعايير الجودة.')),
                const SizedBox(height: 14),
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: codexText(context, 'ابحث في العناوين والمحتوى والتصنيفات'),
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
                    _filterChip('all', codexText(context, 'الكل')),
                    _filterChip('published', codexText(context, 'منشور')),
                    if (canManage) _filterChip('draft', codexText(context, 'مسودات')),
                    if (canManage) _filterChip('pending_review', codexText(context, 'بانتظار المراجعة')),
                    if (canManage) _filterChip('archived', codexText(context, 'مؤرشف')),
                  ]),
                ),
                const SizedBox(height: 12),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Center(child: Text(codexText(context, 'لا توجد مقالات مطابقة. ابدأ بإضافة دليل العمل الأول.'))),
                  )
                else
                  for (final article in visible)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        leading: CircleAvatar(child: Icon(_categoryIcon(article['category'] as String?))),
                        title: Text(article['title'] as String? ?? codexText(context, 'بدون عنوان'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            [
                              if ((article['category'] as String? ?? '').isNotEmpty) article['category'] as String,
                              _articleTypeLabel(article['article_type'] as String?),
                              codexText(context, 'الإصدار ${article['version'] ?? 1}'),
                              if ((article['tags'] as List? ?? []).isNotEmpty) (article['tags'] as List).join(', '),
                              _statusLabel(article['status'] as String?),
                              if (article['visibility'] == 'owner_admin') codexText(context, 'للمالك والمدير فقط'),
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
                                  if (value == 'submit_review') _submitForReview(article);
                                  if (value == 'approve') _reviewArticle(article, 'approved');
                                  if (value == 'reject') _reviewArticle(article, 'rejected');
                                  if (value == 'unpublish') _reviewArticle(article, 'unpublished');
                                  if (value == 'archive') _reviewArticle(article, 'archived');
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(value: 'edit', child: Text(codexText(context, 'تعديل'))),
                                  if (article['status'] == 'draft')
                                    PopupMenuItem(value: 'submit_review', child: Text(codexText(context, 'إرسال للمراجعة'))),
                                  if (article['status'] == 'pending_review') ...[
                                    PopupMenuItem(value: 'approve', child: Text(codexText(context, 'اعتماد ونشر'))),
                                    PopupMenuItem(value: 'reject', child: Text(codexText(context, 'رفض وإرجاع لمسودة'))),
                                  ],
                                  if (article['status'] == 'published') ...[
                                    PopupMenuItem(value: 'unpublish', child: Text(codexText(context, 'إرجاع لمسودة'))),
                                    PopupMenuItem(value: 'archive', child: Text(codexText(context, 'أرشفة'))),
                                  ],
                                  if (article['status'] == 'archived')
                                    PopupMenuItem(value: 'unpublish', child: Text(codexText(context, 'إرجاع لمسودة'))),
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

  String _articleTypeLabel(String? type) => switch (type) {
    'sop' => codexText(context, 'إجراء تشغيل'), 'guide' => codexText(context, 'دليل'), 'troubleshooting' => codexText(context, 'حل مشكلة'),
    'policy' => codexText(context, 'سياسة'), 'reference' => codexText(context, 'مرجع'), _ => codexText(context, 'دليل'),
  };

  String _statusLabel(String? status) => switch (status) {
    'published' => codexText(context, 'منشور'),
    'pending_review' => codexText(context, 'بانتظار المراجعة'),
    'archived' => codexText(context, 'مؤرشف'),
    _ => codexText(context, 'مسودة'),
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
  late final TextEditingController _tags;
  late final TextEditingController _relatedId;
  late final TextEditingController _reviewDue;
  late String _visibility;
  late String _articleType;
  late String _relatedType;

  @override
  void initState() {
    super.initState();
    final article = widget.article;
    _title = TextEditingController(text: article?['title'] as String? ?? '');
    _summary = TextEditingController(text: article?['summary'] as String? ?? '');
    _content = TextEditingController(text: article?['content'] as String? ?? '');
    _category = TextEditingController(text: article?['category'] as String? ?? 'عام');
    _tags = TextEditingController(text: (article?['tags'] as List? ?? []).join(', '));
    _relatedId = TextEditingController(text: article?['related_entity_id'] as String? ?? '');
    _reviewDue = TextEditingController(text: article?['review_due_at'] as String? ?? '');
    _visibility = article?['visibility'] as String? ?? 'team';
    _articleType = article?['article_type'] as String? ?? 'guide';
    _relatedType = article?['related_entity_type'] as String? ?? 'none';
  }

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _content.dispose();
    _category.dispose();
    _tags.dispose();
    _relatedId.dispose();
    _reviewDue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(codexText(context, widget.article == null ? 'إضافة مقال للمعرفة الداخلية' : 'تعديل المقال')),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width < 640 ? MediaQuery.sizeOf(context).width * .88 : 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _title, decoration: InputDecoration(labelText: codexText(context, 'عنوان المقال *'))),
            const SizedBox(height: 10),
            TextField(controller: _summary, maxLines: 2, decoration: InputDecoration(labelText: codexText(context, 'ملخص مختصر'))),
            const SizedBox(height: 10),
            TextField(controller: _category, decoration: InputDecoration(labelText: codexText(context, 'التصنيف'))),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _articleType,
              decoration: InputDecoration(labelText: codexText(context, 'نوع المقال')),
              items: [
                DropdownMenuItem(value: 'sop', child: Text(codexText(context, 'إجراء تشغيل'))),
                DropdownMenuItem(value: 'guide', child: Text(codexText(context, 'دليل'))),
                DropdownMenuItem(value: 'troubleshooting', child: Text(codexText(context, 'حل مشكلة'))),
                DropdownMenuItem(value: 'policy', child: Text(codexText(context, 'سياسة'))),
                DropdownMenuItem(value: 'reference', child: Text(codexText(context, 'مرجع'))),
              ],
              onChanged: (v) => setState(() => _articleType = v ?? _articleType),
            ),
            const SizedBox(height: 10),
            TextField(controller: _tags, decoration: InputDecoration(labelText: codexText(context, 'وسوم مفصولة بفاصلة'))),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _relatedType,
              decoration: InputDecoration(labelText: codexText(context, 'نوع العنصر المرتبط')),
              items: [
                DropdownMenuItem(value: 'none', child: Text(codexText(context, 'بدون ربط'))),
                DropdownMenuItem(value: 'project', child: Text(codexText(context, 'مشروع'))),
                DropdownMenuItem(value: 'task', child: Text(codexText(context, 'مهمة'))),
                DropdownMenuItem(value: 'client', child: Text(codexText(context, 'عميل'))),
                DropdownMenuItem(value: 'social_campaign', child: Text(codexText(context, 'حملة سوشيال'))),
              ],
              onChanged: (v) => setState(() => _relatedType = v ?? 'none'),
            ),
            if (_relatedType != 'none') ...[
              const SizedBox(height: 8),
              TextField(controller: _relatedId, decoration: InputDecoration(labelText: codexText(context, 'معرف العنصر (UUID)'))),
            ],
            const SizedBox(height: 8),
            TextField(controller: _reviewDue, decoration: InputDecoration(labelText: codexText(context, 'موعد المراجعة القادم (YYYY-MM-DD)'))),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _visibility,
              decoration: InputDecoration(labelText: codexText(context, 'مستوى الإتاحة')),
              items: [
                DropdownMenuItem(value: 'team', child: Text(codexText(context, 'كل أعضاء الفريق بعد النشر'))),
                DropdownMenuItem(value: 'owner_admin', child: Text(codexText(context, 'المالك والمدير فقط'))),
              ],
              onChanged: (value) => setState(() => _visibility = value ?? 'team'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _content,
              minLines: 8,
              maxLines: 14,
              decoration: InputDecoration(
                labelText: codexText(context, 'المحتوى *'),
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(codexText(context, 'إلغاء'))),
        FilledButton(
          onPressed: () {
            final title = _title.text.trim();
            final content = _content.text.trim();
            if (title.isEmpty || content.isEmpty) return;
            final reviewText = _reviewDue.text.trim();
            final reviewDate = reviewText.isEmpty ? null : DateTime.tryParse(reviewText);
            if (reviewText.isNotEmpty && reviewDate == null) return;
            final relatedId = _relatedId.text.trim();
            if (_relatedType != 'none' && relatedId.isNotEmpty &&
                !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(relatedId)) return;
            if (_relatedType != 'none' && relatedId.isEmpty) return;
            final tags = _tags.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
            final slug = title.toLowerCase()
                .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), '-')
                .replaceAll(RegExp(r'^-+|-+$'), '');
            Navigator.pop(context, {
              'title': title,
              'slug': slug.isEmpty ? 'article-' + DateTime.now().microsecondsSinceEpoch.toString() : slug,
              'summary': _summary.text.trim().isEmpty ? null : _summary.text.trim(),
              'content': content,
              'category': _category.text.trim().isEmpty ? 'عام' : _category.text.trim(),
              'visibility': _visibility,
              'article_type': _articleType,
              'tags': tags,
              'related_entity_type': _relatedType == 'none' ? null : _relatedType,
              'related_entity_id': _relatedType == 'none' ? null : relatedId,
              'review_due_at': reviewDate?.toIso8601String().substring(0, 10),
            });
          },
          child: Text(codexText(context, 'حفظ كمسودة')),
        ),
      ],
    ),
  );
}


class _ControlCenterHero extends StatelessWidget {
  const _ControlCenterHero({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withOpacity(.7)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.primary.withOpacity(.09),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(icon, color: colors.primary, size: 25),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 9,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
