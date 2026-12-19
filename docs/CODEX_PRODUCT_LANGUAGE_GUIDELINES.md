# CODEX Product Language Guidelines

## Product principle

CODEX must feel like a finished, human-designed business product. Everyday screens speak to the person using the system, not to the engineering team.

## Never show in everyday workspace screens

- Backend, database, provider, or infrastructure names such as Supabase or Firebase.
- Internal implementation notes, migration counts, deployment details, build states, or developer TODOs.
- Progress statements such as "X% complete", "remaining work", "not connected yet", or "under development".
- Sample/demo/mock labels unless the user is explicitly working in a clearly marked demo environment.
- Technical table names, IDs, raw exception messages, stack traces, API responses, or permission implementation details.
- Claims that data is live, synced, backed up, secure, or complete unless that state is actually verified and relevant.

## Natural empty states

Use a helpful next step, not a system explanation.

Examples:
- No clients: "لا يوجد عملاء حتى الآن" with an action to add a client.
- No tasks: "يوم هادئ! لا توجد مهام تحتاج إلى متابعة الآن."
- No social posts: "ابدأ بتجهيز أول منشور."
- No notifications: "أنت على اطلاع بكل جديد."

## Natural error messages

Explain what the person can do. Keep technical details in protected logs.

Examples:
- Save failure: "تعذر حفظ التغييرات. حاول مرة أخرى."
- Loading failure: "لم نتمكن من تحميل البيانات الآن. حاول مرة أخرى."
- Connection issue: "الاتصال غير مستقر. تحقق من الشبكة ثم حاول مجددًا."
- Permission denied: "ليس لديك صلاحية لتنفيذ هذا الإجراء."

Never expose raw exception strings to regular users.

## Where technical diagnostics belong

Operational details belong only in the restricted Control Center / infrastructure and audit tools, available to authorized administrators. They must not appear in Home, CRM, Clients, Tasks, Social Hub, Team Hub, or ordinary Settings.

## Tone and localization

- Arabic is the default product language; English is supported consistently.
- Use concise, natural Egyptian-friendly Modern Standard Arabic for business contexts.
- Keep labels action-oriented and consistent.
- Avoid robotic phrasing, excessive status banners, unnecessary explanatory cards, and repeated notices.
- Do not add decorative copy that does not help the user complete a task.

## Truthfulness

Natural language must never conceal a real failure. If a feature is unavailable, report the user impact clearly and offer a next step. Do not claim an operation succeeded until the operation actually succeeds.
