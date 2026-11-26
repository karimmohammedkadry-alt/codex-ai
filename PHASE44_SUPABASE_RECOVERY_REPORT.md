# CODEX Phase 44 — Live Supabase schema recovery and multi-Owner RBAC

Date: 26 November 2026

## Live database work completed
- Recovered the partial live schema by applying the four source migrations in order.
- Patched the initial role seed to use `owner`, `admin`, and `member`.
- Patched the RBAC role conversion so existing `owner` rows remain Owners instead of falling through to Member.
- Omitted the single-Owner unique index from the username-auth migration.
- Confirmed the live public schema now contains 21 CODEX tables.
- Confirmed both `KARIM` (`[REDACTED_OWNER_EMAIL]`) and `Hema` (`[REDACTED_OWNER_EMAIL]`) are active Owners.
- Confirmed the permission matrix has 26 permission keys: Owner 26 allowed, Admin 22 allowed, Member 11 allowed.
- Confirmed RLS policies exist across the 21 application tables and the key user/role/permission/client tables.
- Ran transactional RBAC smoke tests against the live database: two Owner rows coexist; Owner permission overrides work; Member allow/deny overrides resolve; Admin receives operational permissions but cannot change user permissions; Owner role and activation RPCs work. Test fixture rows were rolled back.
- Restricted anonymous table access and revoked direct user/override mutation paths. Owner mutations use validated RPCs; user creation remains behind the Edge Function.

## Security review
- Supabase security advisors no longer report anonymous access to the security-definer functions after grants were tightened.
- Remaining warnings: authenticated execution of selected security-definer helper/RPC functions (required for RLS and validated Owner actions), and leaked-password protection is disabled in Auth settings.
- Trigger-only functions have direct execution revoked; helper functions are executable by authenticated users where policies require them.

## Source fixes in this package
- Preserve existing Owners during role migration.
- Remove the one-Owner index from the migration and add an idempotent compatibility migration.
- Update user-management UI wording for multiple Owners and show Owners as having full permissions.
- Update Edge Function response wording to say Owner, not Super Admin / unique Owner.
- Update regression fixtures to use the new role vocabulary and UUID-shaped Supabase Auth subjects.

## Not yet verified
- The Edge Function source wording is updated in this archive, but deployment of the new source version was not completed.
- Flutter and Dart SDK are unavailable in this environment; `flutter pub get`, `flutter analyze`, and `flutter test` were not run.
- The source archive has no generated `web/` platform directory. `run_web.bat` and `build_web.bat` now generate it with Flutter tooling on the development machine before running/building Web.
- The two pre-existing Auth email addresses still need to be changed to `karim@codex.invalid` and `hema@codex.invalid` respectively for the current username-login implementation. Keep their real contact emails in `app_users.email`; see `AUTH_USERNAME_MAPPING.md`.
- Full authenticated HTTP tests for login, account creation, role changes, per-user overrides, and RLS remain required.
- Direct SQL execution does not register migration history with the Supabase CLI. Reconcile migration history before using `supabase db push`.
