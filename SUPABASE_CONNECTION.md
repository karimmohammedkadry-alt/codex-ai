# CODEX Supabase connection configuration

Production Supabase project: `CODEX SYSTEM`
Project ref: `oogqvkespiaevnmuvozb`
Region: `eu-west-1`
URL: `https://oogqvkespiaevnmuvozb.supabase.co`

The Flutter client receives only the Supabase URL and a publishable key (or legacy anon key) through Dart compile-time defines. The service-role/secret key must remain server-side in Edge Function secrets.

## Run the Flutter application

Install dependencies:

```sh
flutter pub get
```

Run Web:

```sh
flutter run -d chrome \
  --dart-define=APP_ENV=development \
  --dart-define=SUPABASE_URL=https://oogqvkespiaevnmuvozb.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

For Windows or Android, use the same Dart defines with the appropriate device target. The repository includes platform runner files for Web, Windows, and Android.

## Current production database status

- PostgreSQL 17 is active and healthy.
- The public schema currently has 70 tables; all 70 have Row Level Security enabled.
- Authentication uses private username/password login through the `codex-username-login` Edge Function.
- Supported application roles are Owner, Admin, and Member.
- Supabase is the only application authentication/database backend. The legacy `firebase_uid` column name stores the Supabase Auth UUID and is retained for compatibility; it is not a Firebase connection.

## Current Edge Function status

Confirmed active in production:
- `codex-create-user`
- `codex-username-login`
- `codex-ai-assistant`
- `check-infrastructure`
- `generate-owner-weekly-pdf`
- `test-api-integration`

`codex-automation-engine` is intentionally retired (HTTP 410); database event triggers process automation.

Social OAuth/sync functions exist in the repository but are not yet deployed to production. See `SOCIAL_ACCOUNT_CONNECTION_GUIDE.md`. Do not attempt provider authorization until the functions and Meta/TikTok secrets are deployed and verified.

## Required security settings

1. Keep public sign-up disabled.
2. Enable leaked-password protection in Supabase Auth password security. It was reported disabled during the latest audit.
3. Keep `SUPABASE_SERVICE_ROLE_KEY` and all provider secrets in Supabase server-side secrets only.
4. Keep RLS enabled and test each role against the live policies before release.

## Migration safety

Migration files are under `supabase/migrations/`. Compare local and remote history before any deployment. The Phase 62 audit branch reconciles the local filename for `harden_client_excel_import_idempotency` with the version already recorded remotely. No production schema or business data was changed by that filename correction.

Do not run `supabase db push` if local and remote migration versions differ. Review `supabase/MIGRATION_RECONCILIATION.md` first.

## Release verification

GitHub Actions builds Web, Windows, and an Android debug/internal-test APK. The Android workflow is not a signed Play Store release. A successful artifact must only be claimed after the relevant GitHub Actions run completes successfully.
