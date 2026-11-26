# CODEX Phase 43 — Supabase-only company authentication

## Implemented in source
- Removed Firebase Core/Auth packages and Firebase initialization from the Flutter runtime.
- Supabase is now the only authentication and database provider.
- Login screen uses username + password only; no public sign-up, social providers, email-based login UI, or phone login.
- Username is mapped internally to a reserved `@codex.invalid` identity for Supabase password auth.
- Added database-backed role/permission loading from `app_users` and `user_permission_overrides`.
- Added owner-only `codex-create-user` Edge Function. It validates the caller's Supabase session and active Owner role before using the server-side Admin API.
- Added user creation UI for Admin/Member accounts with validation and password minimum length.
- Owner role is unique at database level and cannot be created or assigned from the user-management interface/RPC.
- Profile password change uses Supabase Auth.
- Added migration to map Supabase Auth UUIDs to the existing legacy `firebase_uid` reference column, preserving existing foreign keys.
- Updated setup, bootstrap, and security documentation.

## Required deployment steps
1. Apply `202611240002_supabase_username_auth.sql` after previous migrations.
2. Disable public signups in Supabase Auth.
3. Deploy `codex-create-user` Edge Function.
4. Bootstrap the one Owner using `supabase/bootstrap/first_admin_template.sql` and a real Supabase Auth UID.
5. Build with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` only.

## Not verified
- Flutter/Dart SDK was not available; `flutter pub get`, `flutter analyze`, `flutter test`, and platform builds were not run.
- No live Supabase project was connected; SQL migrations, Edge Function deployment, username login, RLS, account disable behavior, and Owner-only user creation need live integration testing.
- The synthetic `@codex.invalid` email identity must be validated against the target Supabase project's Auth email validation/configuration before production use.


## Superseded status note (26 Nov 2026)
The earlier statement that no live Supabase project was connected is historical and no longer current. The live CODEX SYSTEM project has since received the schema migrations and multi-Owner RBAC correction. See `PHASE44_SUPABASE_RECOVERY_REPORT.md` for the verified current state.
