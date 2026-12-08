# C O ᗪ Ξ X System — CODEX 2.0

Flutter application for internal company operations and CRM. Authentication and business data use **Supabase only**.

## Authentication model
- Private company access: username + password only.
- No public sign-up, social sign-in, email login, or phone login.
- Multiple active Owners are supported. Owner accounts are provisioned through a trusted setup procedure; the app creates Admin and Member accounts.
- Only the active Owner can create Admin and Member accounts, change their roles, disable accounts, and manage permission overrides.
- User creation runs through the `codex-create-user` Supabase Edge Function. The Supabase service-role key exists only in Edge Function secrets and must never be added to Flutter or committed files.
- The Flutter client sends username + password to the `codex-username-login` Edge Function. The function securely resolves the username to the linked Auth user's current email and performs Supabase password authentication. This supports Owner accounts using their Gmail Auth identities and Admin/Member accounts using reserved `@codex.invalid` identities.
- The service-role key is used only inside Edge Functions; the client receives a normal Supabase session and never receives privileged credentials.

## Supabase setup
1. Create a Supabase project.
2. Apply migrations in order:
   - `202611200001_initial_codex_schema.sql`
   - `202611200002_security_hardening.sql`
   - `202611240001_owner_admin_member_rbac.sql`
   - `202611240002_supabase_username_auth.sql`
   - `202611260001_multi_owner_compatibility.sql`
3. In Supabase Auth settings, disable public sign-ups. The application must not expose sign-up routes.
4. Deploy `supabase/functions/codex-create-user` and `supabase/functions/codex-username-login`. Both use the platform-provided `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` secrets. Never place the service-role key in the client.
5. Create the initial Auth user manually in the Supabase Dashboard, then run `supabase/bootstrap/first_admin_template.sql` with that Auth UID. The bootstrap template provisions one Owner; repeat the trusted process for any additional Owner. Change each temporary password immediately.
6. This project is currently Web-first. Generate the Flutter Web platform (the source archive does not include generated web scaffolding) and run:

```sh
flutter create --platforms=web .
flutter pub get
flutter run -d chrome --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

For a production build, use `build_web.bat` or `flutter build web --release` with the same compile-time defines. `run_web.bat` generates the Web platform automatically when it is missing.

## Important security notes
- The legacy database column `firebase_uid` is retained only to avoid a destructive foreign-key rewrite. It now stores the Supabase Auth UUID (`auth.uid()`).
- PostgreSQL RLS is authoritative; client-side route checks are only a navigation convenience.
- Disabled users are rejected by the database's active-user resolver even if an Auth session token remains valid.
- Never send the Supabase Secret/Service Role key in chat, source code, screenshots, or client build arguments.

## Verify locally

```sh
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
```

Live Supabase schema/RBAC checks were completed for the configured CODEX SYSTEM project; see `PHASE44_SUPABASE_RECOVERY_REPORT.md`. Username login is handled by `codex-username-login`; Owner Auth emails do not need to be changed to synthetic addresses. Flutter/Dart SDK and a real password login test are still required to verify a built client end-to-end.
