# CODEX Backend Service Contracts — Phase 49

هذه القائمة تصف ما هو موجود في المستودع حاليًا، ولا تعني أن كل الوحدات اكتمل ربطها أو اختبارها على الإنتاج.

## خدمات موجودة في الكود

| المجال | التنفيذ الحالي | ملاحظات وحدود |
|---|---|---|
| Authentication | `AuthService` + `SessionRepository` | Supabase Auth باسم المستخدم وكلمة المرور |
| Access Control | `AccessControlService` + `AccessPolicy` | صلاحيات الواجهة فقط؛ RLS هو المرجع الأمني |
| Clients | `SupabaseClientsRepository` + Demo repository | القراءة والكتابة عبر RLS |
| CRM Activities | `SupabaseCrmRepository` + Demo repository | سجل الأنشطة مرتبط بنطاق العميل |
| Tasks | `SupabaseTasksRepository` + Demo repository | الإسناد والنطاق يخضعان إلى RLS |
| Projects | `SupabaseProjectsRepository` + Demo repository | إدارة المشروعات وفق صلاحيات قاعدة البيانات |
| Notifications | `SupabaseNotificationsRepository` | تحميل الإشعارات وتحديث حالة القراءة |
| User Management | `UserManagementRepository` | يعتمد على Auth وRPC وEdge Function؛ يحتاج استمرار اختبار تدفقات الإدارة |
| App Settings | Riverpod state providers | التفضيلات الحالية داخل الذاكرة وليست تخزينًا دائمًا |

## وحدات لم يثبت اتصالها بقاعدة البيانات بعد

- Finance
- Human Resources
- CODEX Chat
- CODEX AI Agents
- Reports: يجب تثبيت مصدر كل مؤشر وطريقة حسابه قبل اعتماد الأرقام.

أي بيانات معروضة داخل شاشات Preview أو Sample لا تُعامل كبيانات محفوظة أو حقيقية.

## قواعد تنفيذ موحدة
1. لا تستدعِ Supabase مباشرة من Widgets؛ استخدم Repository أو Service عبر Riverpod.
2. كل Repository يعرّف عقدًا واضحًا للقراءة والكتابة والحذف، ويعيد نماذج Domain لا خرائط JSON للواجهة.
3. عمليات الصلاحيات والإسناد والاستيراد والتصدير وإنشاء المستخدمين الحساسة تنفذ عبر RPC/Edge Function موثوقة.
4. لا تكرر منطق تعيين المستخدم الحالي أو معالجة أخطاء Supabase في كل شاشة.
5. لا تستخدم Demo repository تلقائيًا عند فشل الاتصال أو غياب الإعداد.
6. لا تعرض تفاصيل Postgres أو RLS أو مفاتيح الخادم للمستخدم.
7. كل عملية كتابة يجب أن تعالج حالات عدم وجود سجل متاح للتعديل أو الحذف، وألا تعتبر نجاح الطلب نجاحًا إذا لم يتغير أي سجل.
8. لا تضف migrations إلى مشروع الإنتاج في هذه المرحلة.

## الترتيب التالي
- إكمال توحيد طبقة الأخطاء.
- مراجعة عقود المستودعات الحالية وتوحيد طريقة حقنها.
- بناء عقود Finance وHR وChat وAI بعد تحديد نماذجها وعملياتها.
- بناء مصدر تقارير موثوق من البيانات الفعلية، لا من قيم ثابتة أو Sample.
- إضافة اختبارات Repository/RPC/Edge Function على مشروع اختبار معزول.
