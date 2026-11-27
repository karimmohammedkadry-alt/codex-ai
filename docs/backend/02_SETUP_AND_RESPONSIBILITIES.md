# إعداد Supabase ومسؤوليات التشغيل

## إعداد المشروع
1. استخدم مشروع Supabase مخصصًا لـ CODEX.
2. طبّق ملفات migrations بالتسلسل الموجود في README، بعد مراجعة بيئة الهدف.
3. عطّل Public Sign Ups في Authentication settings؛ لا يوجد تسجيل ذاتي.
4. انشر Edge Function باسم `codex-create-user`.
5. احتفظ بـ `SUPABASE_SERVICE_ROLE_KEY` داخل أسرار Edge Functions فقط. لا يوضع في Flutter أو ملفات Git أو المحادثات.
6. أنشئ حسابات Owner من إجراء موثوق خارج التسجيل العام، ثم تحقق من ربط Auth UID بسجل `app_users`.
7. استخدم اسم المستخدم وكلمة المرور للدخول، وغيّر أي كلمة مرور مؤقتة فورًا.

## نموذج الدخول والأدوار
- Supabase Auth فقط، باسم مستخدم وكلمة مرور.
- لا Google ولا Apple ولا Microsoft ولا بريد حقيقي ولا رقم هاتف ولا إنشاء حساب ذاتي.
- لأن Supabase password auth يقبل email/phone وليس username خامًا، يحوّل التطبيق اسم المستخدم داخليًا إلى `${username}@codex.invalid`. هذا عنوان اصطناعي غير مخصص للمراسلات.
- الأدوار المعتمدة ثلاثة: Owner وAdmin وMember.
- يمكن وجود أكثر من Owner نشط. تتم تهيئة حسابات Owner من إجراء موثوق؛ واجهة إدارة المستخدمين تنشئ Admin وMember ولا تمنح Owner.
- Owner وحده يدير صلاحيات المستخدمين التفصيلية. صلاحيات الواجهة لا تحل محل سياسات PostgreSQL RLS.
- إنشاء الحسابات من Edge Function يتحقق من جلسة المستخدم ومن كونه Owner نشطًا قبل استخدام Admin API.
- تعطيل المستخدم يمنع مروره من active-user resolver وسياسات RLS حتى لو بقيت جلسة Auth على جهازه.

## تشغيل Flutter
مرر `SUPABASE_URL` و`SUPABASE_PUBLISHABLE_KEY` كـ dart-define. لا تمرر Secret/Service Role key أبدًا.
