import 'package:flutter/material.dart';
import '../../../core/localization/codex_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/core_providers.dart';

class SocialContentPage extends ConsumerStatefulWidget {
  const SocialContentPage({required this.canView, required this.canCreate, required this.canEdit, required this.canSchedule, required this.canPublish, required this.canDelete, super.key});
  final bool canView;
  final bool canCreate;
  final bool canEdit;
  final bool canSchedule;
  final bool canPublish;
  final bool canDelete;
  @override
  ConsumerState<SocialContentPage> createState() => _SocialContentPageState();
}

class _SocialContentPageState extends ConsumerState<SocialContentPage> {
  late Future<_ContentData> _future;
  @override
  void initState() {
    super.initState();
    // Do not issue social-data requests for users who cannot view this page.
    _future = widget.canView
        ? _load()
        : Future.value(const _ContentData([], [], []));
  }

  @override
  void didUpdateWidget(covariant SocialContentPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.canView && widget.canView) {
      _future = _load();
    } else if (oldWidget.canView && !widget.canView) {
      _future = Future.value(const _ContentData([], [], []));
    }
  }

  Future<_ContentData> _load() async {
    final db = ref.read(supabaseClientProvider);
    if (db == null) throw StateError('Supabase غير متصل');
    Future<List<Map<String, dynamic>>> loadAll({
      required String table,
      required String columns,
      required String orderBy,
      bool ascending = true,
      bool activeOnly = false,
    }) async {
      const pageSize = 500;
      final output = <Map<String, dynamic>>[];
      var offset = 0;
      while (true) {
        final page = activeOnly
            ? await db.from(table).select(columns)
                .eq('is_active', true)
                .order(orderBy, ascending: ascending)
                .order('id', ascending: true)
                .range(offset, offset + pageSize - 1)
            : await db.from(table).select(columns)
                .order(orderBy, ascending: ascending)
                .order('id', ascending: true)
                .range(offset, offset + pageSize - 1);
        output.addAll(page.map((row) => Map<String, dynamic>.from(row)));
        if (page.length < pageSize) break;
        offset += page.length;
      }
      return output;
    }

    final values = await Future.wait([
      loadAll(table: 'social_posts', columns: '*', orderBy: 'scheduled_at'),
      loadAll(table: 'social_accounts', columns: 'id,display_name,platform', orderBy: 'display_name', activeOnly: true),
      loadAll(table: 'social_campaigns', columns: 'id,name,platform', orderBy: 'name'),
    ]);
    return _ContentData(values[0], values[1], values[2]);
  }

  void _refresh() {
    if (!mounted || !widget.canView) return;
    setState(() => _future = _load());
  }
  String _status(String? value) => switch(value) {
    'idea' => 'فكرة', 'draft' => 'مسودة', 'approved' => 'معتمد',
    'scheduled' => 'مجدول', 'published' => 'منشور', 'cancelled' => 'ملغي', _ => 'غير محدد',
  };
  String _type(String? value) => switch(value) {
    'reel' => 'Reel', 'post' => 'Post', 'story' => 'Story', 'carousel' => 'Carousel',
    'live' => 'Live', 'short' => 'Short', 'video' => 'Video', _ => 'محتوى',
  };
  String _platform(String? value) => switch(value) {
    'facebook' => 'Facebook', 'instagram' => 'Instagram', 'tiktok' => 'TikTok',
    'linkedin' => 'LinkedIn', 'youtube' => 'YouTube', _ => 'أخرى',
  };

  Future<void> _add(_ContentData data) async {
    if (!widget.canView || !widget.canCreate) return;
    final db = ref.read(supabaseClientProvider);
    final uid = db?.auth.currentUser?.id;
    if (db == null || uid == null) return;
    final values = await showDialog<Map<String,dynamic>>(
      context: context, builder: (_) => _SocialPostDialog(accounts: data.accounts, campaigns: data.campaigns),
    );
    if (values == null) return;
    try {
      final inserted = await db.from('social_posts')
          .insert({...values, 'created_by_uid': uid})
          .select('id')
          .maybeSingle();
      if (inserted == null) throw StateError('لم يتم إنشاء المنشور.');
      _refresh();
      if (mounted) _message('تمت إضافة المحتوى إلى الخطة.');
    } catch (e) {
      _message('تعذر حفظ المحتوى. راجع البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _edit(Map<String,dynamic> row, _ContentData data) async {
    if (!widget.canView || !widget.canEdit) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    final values = await showDialog<Map<String,dynamic>>(
      context: context,
      builder: (_) => _SocialPostDialog(
        accounts: data.accounts,
        campaigns: data.campaigns,
        initialData: row,
      ),
    );
    if (values == null) return;
    try {
      final updated = await db.from('social_posts').update({
        'title': values['title'],
        'caption': values['caption'],
        'content_type': values['content_type'],
        'campaign_id': values['campaign_id'],
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', row['id']).select('id').maybeSingle();
      if (updated == null) throw StateError('لم يتم تعديل المنشور؛ تحقق من الصلاحيات أو حالة السجل.');
      _refresh();
      _message('تم تحديث بيانات المحتوى.');
    } catch (e) {
      _message('تعذر تعديل المحتوى. راجع البيانات والصلاحيات وحاول مرة أخرى.');
    }
  }

  Future<void> _changeStatus(Map<String,dynamic> row, String status, {DateTime? scheduledAt}) async {
    final canChangeStatus = switch (status) {
      'scheduled' => widget.canSchedule,
      'published' => widget.canPublish,
      'idea' || 'draft' || 'approved' || 'cancelled' => widget.canEdit,
      _ => false,
    };
    if (!widget.canView || !canChangeStatus) return;

    // CODEX records external publication; it does not dispatch posts to providers.
    // Require a real public URL as evidence before allowing the local status change.
    String? publishedUrl;
    if (status == 'published') {
      final controller = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: Directionality.of(context),
          child: AlertDialog(
            title: Text(codexText(context, 'تأكيد النشر الخارجي')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(codexText(context, 'CODEX لا ينشر تلقائيًا على المنصة. الصق رابط المنشور المنشور بالفعل لتسجيله كدليل.')),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: codexText(context, 'رابط المنشور'),
                    hintText: 'https://',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(codexText(context, 'إلغاء')),
              ),
              FilledButton(
                onPressed: () {
                  final uri = Uri.tryParse(controller.text.trim());
                  if (uri == null ||
                      (uri.scheme != 'https' && uri.scheme != 'http') ||
                      uri.host.isEmpty) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(content: Text(codexText(context, 'أدخل رابطًا صحيحًا يبدأ بـ https:// أو http://'))),
                    );
                    return;
                  }
                  Navigator.pop(dialogContext, true);
                },
                child: Text(codexText(context, 'تأكيد التسجيل')),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true || !mounted) {
        controller.dispose();
        return;
      }
      publishedUrl = controller.text.trim();
      controller.dispose();
    }

    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      await db.rpc('transition_codex_social_post', params: {
        'p_post_id': row['id'],
        'p_status': status,
        'p_scheduled_at': scheduledAt?.toUtc().toIso8601String(),
        'p_post_url': publishedUrl,
      });
      _refresh();
      if (status == 'published') {
        _message('تم تسجيل النشر الخارجي ورابطه داخل CODEX فقط. لم يتم إرسال أي محتوى إلى المنصة من التطبيق.');
      }
    } catch (e) {
      _message('تعذر تحديث حالة المحتوى. تحقق من الحالة الحالية والصلاحيات.');
    }
  }

  Future<void> _schedule(Map<String,dynamic> row) async {
    if (!widget.canView || !widget.canSchedule) return;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now));
    if (time == null || !mounted) return;
    final scheduledAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!scheduledAt.isAfter(DateTime.now())) {
      _message('اختار موعدًا لاحقًا للوقت الحالي.');
      return;
    }
    await _changeStatus(row, 'scheduled', scheduledAt: scheduledAt);
  }

  Future<void> _delete(Map<String,dynamic> row) async {
    if (!widget.canView || !widget.canDelete) return;
    final db = ref.read(supabaseClientProvider);
    if (db == null) return;
    try {
      final deleted = await db.from('social_posts').delete()
          .eq('id', row['id']).select('id').maybeSingle();
      if (deleted == null) throw StateError('لم يتم حذف المنشور؛ ربما لم يعد موجودًا أو لا تملك الصلاحية.');
      _refresh();
      _message('تم حذف المحتوى.');
    } catch (e) {
      _message('تعذر حذف المحتوى. تحقق من الصلاحيات وحاول مرة أخرى.');
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(codexText(context, value))));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.canView) return Center(child: Text(codexText(context, 'ليس لديك صلاحية عرض خطة المحتوى.')));
    return FutureBuilder<_ContentData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off_outlined, size: 40),
              const SizedBox(height: 10),
              Text(codexText(context, 'تعذر تحميل خطة المحتوى. تحقق من الاتصال وحاول مرة أخرى.'), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: Text(codexText(context, 'إعادة المحاولة')),
              ),
            ]),
          ),
        );
        final data = snapshot.data!;
        final rows = data.posts;
        final planned = rows.where((e) => ['idea','draft','approved','scheduled'].contains(e['status'])).length;
        final published = rows.where((e) => e['status'] == 'published').length;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ContentPlanHero(
              planned: planned,
              published: published,
              total: rows.length,
              onRefresh: _refresh,
              onAdd: widget.canCreate ? () => _add(data) : null,
            ),
            if (rows.isEmpty) Padding(padding: EdgeInsets.all(24), child: Center(child: Text(codexText(context, 'لا توجد منشورات مخططة بعد.')))),
            for (final row in rows)
              Card(child: ListTile(
                leading: CircleAvatar(child: Icon(row['status'] == 'published' ? Icons.check : Icons.edit_calendar_outlined)),
                title: Text(row['title'] as String? ?? codexText(context, 'محتوى بدون عنوان'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(
                  '${codexText(context, _platform(row['platform'] as String?))} • ${codexText(context, _type(row['content_type'] as String?))} • ${codexText(context, _status(row['status'] as String?))}\n'
                  'الموعد: ${row['scheduled_at'] ?? 'غير محدد'}\n'
                  '${row['post_url'] ?? ''}',
                ),
                isThreeLine: true,
                trailing: (widget.canEdit || widget.canSchedule || widget.canPublish || widget.canDelete) ? PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'edit') {
                      _edit(row, data);
                    } else if (v == 'scheduled') {
                      _schedule(row);
                    } else if (v == 'delete') {
                      _delete(row);
                    } else {
                      _changeStatus(row, v);
                    }
                  },
                  itemBuilder: (_) => [
                    if (widget.canEdit) ...[
                      PopupMenuItem(value: 'edit', child: Text(codexText(context, 'تعديل المحتوى'))),
                      PopupMenuItem(value: 'idea', child: Text(codexText(context, 'فكرة'))),
                      PopupMenuItem(value: 'draft', child: Text(codexText(context, 'مسودة'))),
                      PopupMenuItem(value: 'approved', child: Text(codexText(context, 'معتمد'))),
                      PopupMenuItem(value: 'cancelled', child: Text(codexText(context, 'إلغاء'))),
                    ],
                    if (widget.canSchedule) PopupMenuItem(value: 'scheduled', child: Text(codexText(context, 'جدولة داخل CODEX'))),
                    if (widget.canPublish) PopupMenuItem(value: 'published', child: Text(codexText(context, 'تسجيل أنه نُشر'))),
                    if (widget.canDelete) PopupMenuItem(value: 'delete', child: Text(codexText(context, 'حذف المحتوى'))),
                  ],
                ) : null,
              )),
          ],
        );
      },
    );
  }
}

class _ContentData {
  const _ContentData(this.posts, this.accounts, this.campaigns);
  final List<Map<String,dynamic>> posts, accounts, campaigns;
}

class _SocialPostDialog extends StatefulWidget {
  const _SocialPostDialog({required this.accounts, required this.campaigns, this.initialData});
  final List<Map<String,dynamic>> accounts, campaigns;
  final Map<String,dynamic>? initialData;
  @override
  State<_SocialPostDialog> createState() => _SocialPostDialogState();
}

class _SocialPostDialogState extends State<_SocialPostDialog> {
  final _title = TextEditingController();
  final _caption = TextEditingController();
  late String _platform;
  late String _type;
  String? _accountId;
  String? _campaignId;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialData;
    _title.text = initial?['title'] as String? ?? '';
    _caption.text = initial?['caption'] as String? ?? '';
    _platform = initial?['platform'] as String? ?? 'instagram';
    _type = initial?['content_type'] as String? ?? 'reel';
    _accountId = initial?['social_account_id'] as String?;
    _campaignId = initial?['campaign_id'] as String?;
  }

  @override
  void dispose() { _title.dispose(); _caption.dispose(); super.dispose(); }


  @override
  Widget build(BuildContext context) {
    final matchingAccounts = widget.accounts.where((a) => a['platform'] == _platform).toList();
    final matchingCampaigns = widget.campaigns.where((a) => a['platform'] == _platform).toList();
    return Directionality(
    textDirection: Directionality.of(context),
    child: AlertDialog(
      title: Text(widget.initialData == null ? codexText(context, 'إضافة محتوى إلى الخطة') : codexText(context, 'تعديل المحتوى')),
      content: SizedBox(width: MediaQuery.sizeOf(context).width < 540 ? MediaQuery.sizeOf(context).width * .78 : 480, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _title, decoration: InputDecoration(labelText: codexText(context, 'عنوان المحتوى *'))),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _platform, decoration: InputDecoration(labelText: codexText(context, 'المنصة')),
          items: [
            DropdownMenuItem(value:'facebook',child:Text('Facebook')),
            DropdownMenuItem(value:'instagram',child:Text('Instagram')),
            DropdownMenuItem(value:'tiktok',child:Text('TikTok')),
            DropdownMenuItem(value:'linkedin',child:Text('LinkedIn')),
            DropdownMenuItem(value:'youtube',child:Text('YouTube')),
            DropdownMenuItem(value:'other',child:Text(codexText(context, 'أخرى'))),
          ], onChanged: widget.initialData == null ? (v)=>setState((){_platform=v??_platform;_accountId=null;_campaignId=null;}) : null,
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value:_type, decoration:InputDecoration(labelText: codexText(context, 'نوع المحتوى')),
          items:[
            DropdownMenuItem(value:'reel',child:Text('Reel')),
            DropdownMenuItem(value:'post',child:Text('Post')),
            DropdownMenuItem(value:'story',child:Text('Story')),
            DropdownMenuItem(value:'carousel',child:Text('Carousel')),
            DropdownMenuItem(value:'live',child:Text('Live')),
            DropdownMenuItem(value:'short',child:Text('Short')),
            DropdownMenuItem(value:'video',child:Text('Video')),
          ], onChanged:(v)=>setState(()=>_type=v??_type),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          value:_accountId, decoration:InputDecoration(labelText: codexText(context, 'الحساب المرتبط (اختياري)')),
          items:[
            DropdownMenuItem<String?>(value:null,child:Text(codexText(context, 'بدون حساب محدد'))),
            ...matchingAccounts.map((a)=>DropdownMenuItem<String?>(value:a['id'] as String,child:Text('${a['display_name']}'))),
          ], onChanged: widget.initialData == null ? (v)=>setState(()=>_accountId=v) : null,
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          value:_campaignId, decoration:InputDecoration(labelText: codexText(context, 'الحملة (اختياري)')),
          items:[
            DropdownMenuItem<String?>(value:null,child:Text(codexText(context, 'بدون حملة'))),
            ...matchingCampaigns.map((a)=>DropdownMenuItem<String?>(value:a['id'] as String,child:Text('${a['name']}'))),
          ], onChanged:(v)=>setState(()=>_campaignId=v),
        ),
        const SizedBox(height: 8),
        TextField(controller:_caption,minLines:2,maxLines:5,decoration:InputDecoration(labelText: codexText(context, 'الكابشن / النص'))),
        const SizedBox(height: 8),
      ]))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(context),child:Text(codexText(context, 'إلغاء'))),
        FilledButton(onPressed:(){
          if(_title.text.trim().length<2)return;
          Navigator.pop(context,{
            'social_account_id':_accountId,'campaign_id':_campaignId,'platform':_platform,
            'title':_title.text.trim(),'caption':_caption.text.trim().isEmpty?null:_caption.text.trim(),
            'content_type':_type,
          });
        },child:Text(widget.initialData == null ? codexText(context, 'حفظ الخطة') : codexText(context, 'حفظ التعديلات'))),
      ],
    ),
  );
  }
}


class _ContentPlanHero extends StatelessWidget {
  const _ContentPlanHero({
    required this.planned,
    required this.published,
    required this.total,
    required this.onRefresh,
    required this.onAdd,
  });

  final int planned;
  final int published;
  final int total;
  final VoidCallback onRefresh;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF2563EB), Color(0xFF173B86), Color(0xFF1C2A3D)],
      ),
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(color: const Color(0xFF2563EB).withValues(alpha: .14), blurRadius: 22, offset: const Offset(0, 10)),
      ],
    ),
    child: Stack(
      children: [
        PositionedDirectional(
          end: -34,
          top: -54,
          child: Icon(Icons.auto_awesome_mosaic_rounded, size: 190, color: Colors.white.withValues(alpha: .055)),
        ),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.calendar_view_week_rounded, color: Color(0xFFBFD4FF), size: 19),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('CODEX CONTENT STUDIO', style: TextStyle(color: Color(0xFFEAF1FF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.1))),
                  IconButton(
                    onPressed: onRefresh,
                    tooltip: codexText(context, 'تحديث'),
                    icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(codexText(context, 'خطة المحتوى والنشر'), style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(codexText(context, 'نظّم الأفكار والمسودات ومواعيد النشر داخل CODEX. الجدولة الحالية تنظيمية ولا ترسل المنشورات تلقائيًا إلى المنصات.'), style: TextStyle(color: Color(0xFFDCE8FF), fontSize: 11, height: 1.6)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ContentMetric(label: 'قيد التخطيط', value: planned.toString()),
                  _ContentMetric(label: 'منشور', value: published.toString()),
                  _ContentMetric(label: 'الإجمالي', value: total.toString()),
                ],
              ),
              if (onAdd != null) ...[
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    onPressed: onAdd,
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF173B86)),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(codexText(context, 'إضافة محتوى')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _ContentMetric extends StatelessWidget {
  const _ContentMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white.withValues(alpha: .10))),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
        const SizedBox(width: 7),
        Text(label, style: const TextStyle(color: Color(0xFFDCE8FF), fontSize: 10, fontWeight: FontWeight.w700)),
      ],
    ),
  );
}
