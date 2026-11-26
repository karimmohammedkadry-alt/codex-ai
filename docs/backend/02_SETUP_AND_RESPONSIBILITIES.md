# إعداد Supabase ومسؤوليات التشغيل

## إعداد المشروع
1. أنشئ مشروع Supabase واحدًا خاصًا بـ CODEX.
2. طبّق ملفات migrations بالتسلسل الموجود في README.
3. عطّل Public Sign Ups في Authentication settings؛ لا يوجد تسجيل ذاتي.
4. انشر Edge Function باسم `codex-create-user`.
5. اترك `SUPABASE_SERVICE_ROLE_KEY` داخل أسرار Edge Functions فقط. لا يوضع في Flutter أو ملفات Git أو المحادثات.
6. أنشئ أول مستخدم Auth يدويًا ببريد داخلي `owner@codex.invalid`، ثم نفّذ `supabase/bootstrap/first_admin_template.sql` بعد وضع Auth UID الحقيقي.
7. سجّل الدخول باسم المستخدم `owner` وغيّر كلمة المرور المؤقتة فورًا.

## نموذج الدخول
- Supabase Auth فقط، باسم مستخدم وكلمة مرور.
- لا Google ولا Apple ولا Microsoft ولا بريد حقيقي ولا رقم هاتف ولا إنشاء حساب ذاتي.
- لأن Supabase password auth يقبل email/phone وليس username خامًا، يحوّل التطبيق اسم المستخدم داخليًا إلى `${username}@codex.invalid`. هذا عنوان اصطناعي غير مخصص للمراسلات.
- إنشاء الحسابات من Edge Function يتحقق من جلسة المستخدم ومن كونه Owner نشطًا قبل استخدام Admin API.
- يمكن للـ Owner إنشاء Admin أو Member فقط. لا يمكن إنشاء Owner ثانٍ أو ترقية مستخدم إليه؛ يوجد Owner واحد فقط.
- تعطيل المستخدم يمنع مروره من دالة active-user resolver وسياسات RLS حتى لو بقيت جلسة Auth على جهازه.

## تشغيل Flutter
مرر `SUPABASE_URL` و`SUPABASE_PUBLISHABLE_KEY` كـ dart-define. لا تمرر Secret/Service Role key أبدًا.
