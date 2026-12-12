# استيراد وتصدير Excel في CODEX

آخر مراجعة: 2026-12-12
النطاق الحالي: بيانات العملاء فقط
حالة التنفيذ: موجود جزئيًا — غير معتمد بعد كميزة إنتاج مكتملة

## 1. الموجود حاليًا

### تصدير العملاء

الموضع:
- `lib/features/clients/presentation/clients_page.dart`
- `lib/features/clients/presentation/clients_providers.dart`
- `lib/features/clients/data/clients_repository.dart`

السلوك الحالي:
- زر التصدير يظهر عند امتلاك `clients.export_all`.
- ينشئ ملف XLSX محليًا ويشاركه عبر SharePlus.
- الورقة `Clients` تحتوي فقط على: Name, Company, Phone, Email, Address, Status, Notes.
- الحالات تُكتب بالقيم الداخلية مثل `new` و`contacted`.
- قائمة التصدير تأتي من `clientsProvider`، وليست من استعلام تصدير مستقل.
- مستودع العملاء يطلب السجلات النشطة فقط (`is_archived=false))، ولا يطبق pagination صريحًا. لذلك لا يوجد ضمان بأن التصدير سيشمل كل السجلات إذا تجاوزت نتيجة REST الحد الأقصى المضبوط في المشروع.
- التصدير لا يضيف `custom_fields` أو `source` أو معرف العميل أو المسؤول أو منشئ السجل. هذا يفقد حقولًا مهمة من CODEX Sales Contact Pack لأن بيانات القطاع والتصنيف والاحتياج وروابط السوشيال وغيرها مخزنة في `custom_fields`.
- لا يوجد تعامل UI واضح مع فشل إنشاء الملف أو مشاركته.
- زر التصدير لا يسجل عملية التصدير في سجل التدقيق.

### استيراد العملاء

الموضع:
- `lib/features/settings/presentation/excel_import_training_page.dart`
- `supabase/migrations/20261210231453_excel_import_templates.sql`
- `supabase/migrations/20261212000435_reset_imported_lead_phone_verification.sql`
- `supabase/migrations/20261212000451_secure_client_excel_import_permissions.sql`
- `supabase/migrations/20261212163056_scope_client_import_rows_by_permission.sql`

السلوك الحالي:
- يقبل ملفات `.xlsx` حتى 20 MB.
- صفحة التدريب تقرأ عناوين الورقة الأولى وتحفظ خريطة الأعمدة؛ لا تحفظ محتوى الملف.
- الاستيراد يختار ورقة `قاعدة البيانات الكاملة` إذا وجدت، وإلا يختار أول ورقة فقط.
- يوجد مسار خاص لملف CODEX Sales Contact Pack، مع حفظ حقوله الإضافية داخل `custom_fields`.
- القوالب العامة تتطلب مطابقة عمود الاسم والهاتف.
- توجد معاينة عددية قبل التنفيذ، وحد أقصى 500 سجل جديد لكل عملية.
- يطبّع أرقام الهاتف والأرقام العربية والهندية، ويحسب المكرر داخل الملف وضمن السجلات التي يستطيع المستخدم قراءتها.
- يحتفظ بفرص Sales Contact Pack التي لا تحتوي على هاتف أو لديها رقم غير مكتمل، ويضع ملاحظة تحقق يدوي بدل إسقاطها.
- يسجل ملخص الدفعة في `client_import_batches`.

## 2. النتائج والمخاطر المؤكدة

### Excel Export

1. **حد التصدير غير مضمون:** `SupabaseClientsRepository.getClients()` ينفذ طلبًا واحدًا بلا `range()` أو pagination. التصدير يأخذ نفس القائمة، لذلك قد ينقص عند بلوغ حد REST.
2. **فقدان بيانات مخصصة:** سبعة أعمدة فقط تُصدّر؛ حقول Sales Contact Pack داخل `custom_fields` لا تظهر في الملف.
3. **لا يوجد سجل تصدير فعلي:** جدول `data_export_logs` موجود، لكنه فارغ في Production. الدالة `log_client_export` موجودة، لكن صلاحية EXECUTE الحالية مقتصرة على `postgres` و`service_role` ولا يستدعيها تطبيق Flutter؛ بالتالي التصدير الحالي لا يسجل من نفذه.
4. **نطاق الصلاحية يحتاج توضيحًا:** اسم الإذن `clients.export_all` يوحي بتصدير كل العملاء، لكن البيانات ما زالت محكومة بسياسة RLS الخاصة بقراءة العملاء. أي override يمنح التصدير وحده دون `clients.view_all` لا يحول المستخدم إلى قارئ لكل العملاء. هذا سلوك أمني محافظ، لكنه قد ينتج ملفًا جزئيًا دون توضيح ذلك للمستخدم.
5. **السجلات المؤرشفة مستبعدة:** الاستعلام يفرض `is_archived=false`؛ لا يوجد اختيار لتصدير المؤرشف.

### Excel Import

1. **مصنف متعدد الأوراق لا يُستورد بالكامل:** يتم تجاهل كل الأوراق باستثناء ورقة واحدة؛ كما أن صفحة تدريب القالب تقرأ أول ورقة فقط. ملف IFC Academy السابق ذو التسع أوراق ليس ملف عملاء CRM، ولا يجوز استيراده كعملاء؛ يجب أن يكون له مستورد أكاديمية مستقل بعد تعريف كيانات اللاعبين والاشتراكات والمدفوعات والمرتبات.
2. **المعاينة ليست Dry Run كاملة:** تعرض أعدادًا إجمالية فقط، ولا تعرض صفوفًا فعلية أو أخطاء مفصلة لكل صف قبل التأكيد.
3. **جدول تفاصيل الصفوف غير مستخدم:** `client_import_rows` وسياساته موجودة في قاعدة البيانات، لكن كود الاستيراد لا يكتب إليه. السجل الحالي ملخص دفعة وليس سجل تحقق صفّي.
4. **العملية ليست ذرية بالكامل:** ينشئ التطبيق سجل الدفعة، ثم يدرج العملاء، ثم يحدث الدفعة إلى completed في طلب منفصل. إذا نجح إدراج العملاء وفشل تحديث الدفعة، ستظل السجلات موجودة بينما يظهر سجل العملية failed أو processing.
5. **كشف التكرار يعتمد على صلاحية القراءة:** البحث عن التكرارات يقرأ فقط العملاء المرئيين للمستخدم عبر RLS. قد لا يرى الموظف سجلات زملائه، ولذلك لا يمثل فحصه كشفًا شاملًا على مستوى الشركة.
6. **لا توجد حماية قاعدة بيانات من الاستيراد المتزامن المكرر:** كشف التكرار يجري في التطبيق قبل الإدراج، ولا يوجد مفتاح idempotency أو قيد فريد مناسب لصفوف الاستيراد. عمليتا استيراد متزامنتان قد تتجاوزان فحص بعضهما.
7. **حد المقارنة الحالي 50,000 سجل:** حلقة التحقق تتوقف عند هذا الحد، ولا تصدر تحذيرًا إذا وصلت إليه. فوق ذلك قد لا تُكتشف بعض التكرارات.
8. **قيم Excel ليست مطبّعة لكل الأنواع:** تُقرأ القيم غالبًا عبر `toString()`. الأرقام المخزنة كأرقام قد تفقد الصفر الأول في الهاتف، وتواريخ Excel أو الخلايا الرقمية ذات التنسيق الخاص قد لا تتحول إلى قيم أعمال صحيحة. يجب مطالبة المستخدم بتنسيق الهاتف كنص، وإضافة تحويل صريح للتواريخ والأرقام.
9. **البيانات غير الصالحة لا تُرفض دائمًا:** الأرقام القصيرة تُحتسب كغير صالحة لكنها تُحفظ عمدًا في مسار Sales Contact Pack للتصحيح اليدوي. يجب أن يكون هذا واضحًا في المعاينة، وألا يعمم على قوالب العملاء العادية دون سياسة صريحة.
10. **الاستيراد محدود بالعملاء:** لا توجد حاليًا قوالب/مسارات XLSX مكتملة للموظفين أو المخزون أو المنتجات أو البيانات المالية.

## 3. صلاحيات قاعدة البيانات والإنتاج

- RLS مفعّل على `clients` و`client_import_batches` و`client_import_rows`.
- `client_import_batches` تقيد قراءة السجل بالمنشئ أو من لديه `clients.view_all` مع صلاحية الاستيراد.
- `client_import_rows` تقيد الصفوف عبر ملكية الدفعة.
- إدراج العملاء يتطلب `clients.import` أو `clients.manage` وأن يكون `created_by_user_id` هو المستخدم الحالي.
- Production وقت المراجعة: 0 عميل، 0 دفعة استيراد، 0 صف استيراد، 0 سجل تصدير. لم يتم رفع ملف CODEX Sales Contact Pack ذي 264 سجلًا.
- لا توجد دالة استيراد ذرية أو دالة تصدير مستخدمة من التطبيق.
- لم تُنفذ عملية استيراد أو تصدير حقيقية على Production خلال هذه المراجعة.

## 4. الاختبارات وحالة البناء

- لا توجد اختبارات مخصصة لاستيراد أو تصدير Excel في مجلد `test/`.
- `clients_module_test.dart` يغطي نموذج العميل والمستودع التجريبي فقط.
- `settings_module_test.dart` يغطي إعدادات الواجهة فقط.
- `pubspec.yaml` يعلن `excel` و`file_picker` و`share_plus` و`cross_file`، لكن هذه الحزم الأربع غير موجودة في `pubspec.lock` على الفرع الذي تمت مراجعته. يجب إعادة حل الاعتماديات وتحديث lockfile قبل اعتماد البناء.
- لم يتوفر تشغيل Flutter/Dart في بيئة المراجعة؛ لم يتم ادعاء نجاح تحليل أو بناء أو اختبار.
- استخدام `lengthSync() ?? await length()` متوافق مع واجهة file_picker 13.x، لكن ذلك لا يثبت أن المشروع يحل جميع الاعتماديات أو يبني بنجاح.

## 5. خطة الإصلاح المقترحة

### P0 — قبل اعتماد الميزة
1. حل الاعتماديات وتحديث `pubspec.lock` والتحقق من Flutter analyze/test/build على المنصات المستهدفة.
2. إضافة pagination للتصدير، مع توضيح العدد والنطاق (نشط/مؤرشف/حسب الصلاحية).
3. تصدير كل الحقول التي يحتاجها المستخدم، بما فيها حقول Sales Contact Pack المخصصة، مع الحفاظ على ملف قابل لإعادة الاستيراد.
4. ربط التصدير بتسجيل تدقيق فعلي، وتوحيد صلاحية التطبيق مع RLS والدالة الخلفية.
5. تحويل الاستيراد إلى عملية backend ذرية: إنشاء الدفعة، التحقق من الصفوف، إدخال العملاء، وتحديث الحالة في معاملة واحدة.
6. كتابة `client_import_rows` مع رقم الصف، البيانات الخام/المطبّعة، الأخطاء، الحالة، ومعرف العميل الناتج.

### P1 — سلامة البيانات وتجربة الاستخدام
1. معاينة صفوف فعلية مع اختيار الورقة وخريطة الأعمدة وعدد المكررات والأخطاء قبل التأكيد.
2. جعل اختيار الورقة إلزاميًا عند تعدد الأوراق، وعدم اختيار أول ورقة تلقائيًا في مصنف متعدد الأوراق.
3. إضافة مفاتيح idempotency ومنع التكرار على مستوى الخادم.
4. تحويل الهاتف والتاريخ والأرقام مع قواعد صريحة، وتوضيح الأرقام الناقصة/غير الصالحة.
5. إضافة حالات نجاح/فشل ومؤشر تقدم وإمكانية تنزيل تقرير أخطاء XLSX.
6. اختبار RLS لمستخدم Owner وAdmin وMember، بما في ذلك المستخدم الذي لديه `clients.export_all` دون `clients.view_all`.

### P2 — توسعة نطاق Excel
- قوالب مستقلة للموظفين.
- قوالب مستقلة للمخزون والمنتجات.
- تصدير تقارير مالية وإدارية بعد تحديد الحقول والصلاحيات.
- مستورد مستقل لبيانات IFC Academy؛ لا تستخدم مستورد العملاء الحالي لذلك الملف.

## 6. قرار المراجعة

ميزة Excel الحالية **ليست جاهزة للإنتاج كمنظومة استيراد/تصدير شاملة**. استيراد العملاء الأساسي موجود، وتصدير العملاء الأساسي موجود، لكن التغطية والاكتمال وسلامة المعاملات والتدقيق والاختبارات غير كافية لاعتمادها.

لم يتم تعديل بيانات Production أو تنفيذ عمليات استيراد/تصدير فعلية أو نشر أي تغيير أثناء هذه المراجعة.


## Remediation implementation — 2026-12-12

Branch-only implementation added after the audit:

- Replaced unchecked Supabase client access in the importer with an explicit connection/session error instead of a null-check crash.
- Added typed Excel cell decoding for text, integer, decimal, boolean, date, date-time, time and formula cells. Numeric phone cells are flagged because Excel may have removed leading zeroes; for ordinary templates those rows are rejected, while Sales Contact Pack rows retain the source value in row audit data and leave the normalized phone empty for manual correction.
- Added explicit worksheet selection for training and import; multi-sheet workbooks are no longer silently reduced to the first sheet.
- Added a pre-import preview of up to 15 rows, including validation status/errors.
- Added a transaction-safe `import_clients_excel_atomic` RPC. It writes batch metadata, per-row validation records, imported clients and final counts in one transaction; serializes imports for duplicate detection; checks `clients.import`; and supports same-batch retry without inserting twice.
- Added an XLSX error report containing original row JSON, normalized data, row number, status and validation errors.
- Changed client repository reads to paginate in pages of 1,000.
- Expanded client export to include IDs, contact fields, status labels, notes, source, assignment/creator IDs, custom fields JSON, import batch ID, follow-up timestamps, creation/update timestamps and archive state.
- Connected export and error-report generation to the server-side `log_client_export` audit function with permission checks.
- Added unit tests for phone/name normalization, typed cell parsing, multi-sheet workbook round-trip and complete export fields; added SQL regression assertions for function grants, security-definer status, serialized duplicate checks and row-level audit persistence.

### Deployment / verification gate

- Changes and the new migration are committed to the remediation branch only.
- The two pending migrations were applied to Production in order: weekly report atomic replacement as version `20261212172503`, then Excel import/export audit as version `20261212172505`.
- Database regression assertions passed after migration. No client, import-batch, import-row or export-log records were inserted during deployment.
- Flutter analyze/test/build have not been confirmed green. Recent GitHub Actions runs ended as failures before exposing job-step logs, and Vercel reported a build-rate-limit failure on a prior check.
- Do not claim a production release until the database migration, Flutter tests/build and deployment are verified.
- Inventory, employee and financial Excel flows remain a later phase; no such importers were added in this client-only remediation.


### Production transactional regression run — 2026-12-12

Executed a temporary owner-authenticated SQL integration test inside an explicit transaction and rolled it back:
- A two-row workbook payload with the same client phone/name inserted exactly one client and marked the second row duplicate.
- Two per-row audit records were written for the test batch.
- Repeating the same request with the same batch UUID returned `idempotent_replay=true` and did not insert additional rows.
- `log_client_export('all_clients', ...)` created an audit record during the test transaction.
- A separate anonymous-context transaction confirmed that both import and export-audit RPCs reject unauthenticated callers.
- Both transactions were rolled back. Follow-up Production counts remained clients=0, import batches=0, import rows=0, export logs=0.

This validates the database transaction, duplicate, idempotency, audit and anonymous-denial paths. It does not replace Flutter client integration or UI testing.
