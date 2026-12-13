# CODEX System 2.0

CODEX is a private company-operations platform built with Flutter and Supabase. The application targets Web, Windows Desktop, and Android.

## Product areas

The current Flutter source includes:

- Workspace dashboard and company overview
- Clients, client profiles, assignments, and CRM
- Sales pipeline and sales activity
- Tasks, projects, project lifecycle, and knowledge base
- Finance/ERP, invoices, payments, contracts, and signature-status tracking
- Team users, attendance, employee targets, chat, and notifications
- Reports, audit logs, settings, and profile
- Automation, AI assistant, infrastructure monitoring, API integrations
- Social accounts, content, campaigns, and analytics screens

A screen being present does not by itself prove that its external provider or production integration is live. See **Production integration status** below.

## Latest production database cleanup

- Consolidated 11 duplicate permissive SELECT policy pairs into 11 single policies using OR-combined predicates. The migration is tracked at `supabase/migrations/20261213210000_merge_duplicate_select_policies_phase63.sql`.
- Verified after application: all 70/70 public tables retain RLS enabled, and no table/action/role group has more than one permissive policy.

## Operating mode

- Business records, CRM, finance, tasks, projects, reporting, and integrations are cloud-backed through Supabase and require an active network connection. No offline-first business-data mode is part of the intended product behavior.
- The App Lock is a device-local privacy gate only; it does not store business records or enable offline business workflows. Supported methods are PIN, pattern, and password. Biometric/Windows Hello unlock has been removed.

## Platforms and build status

- **Web:** release build is configured in GitHub Actions.
- **Windows:** release build is configured and packaged as a ZIP containing the Flutter runner files.
- **Android:** the current workflow creates a **debug/internal-test APK**, not a Play Store-ready signed release APK. Release signing requires a protected Android keystore and credentials.
- CI uses Flutter **3.50.3**.

Local prerequisites: Flutter 3.50.3, Android SDK for Android builds, and Visual Studio with the Desktop development with C++ workload for Windows builds.

### Run locally

Install dependencies:

```sh
flutter pub get
```

Run Web:

```sh
flutter run -d chrome \
  --dart-define=APP_ENV=development \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Run Windows or Android with the same three `--dart-define` values and the appropriate Flutter device target.

Verify source and tests:

```sh
flutter analyze
flutter test
```

## Authentication and permissions

- Private company access uses **username + password**.
- Public sign-up, social sign-in, email login, and phone login are not part of the app's intended authentication flow.
- Supported roles: **Owner, Admin, Member**.
- Multiple active Owners are supported.
- Only an active Owner can create Admin/Member accounts, change their roles, deactivate accounts, and manage per-user permission overrides.
- Account creation uses the `codex-create-user` Edge Function.
- Username login uses `codex-username-login`, which resolves the username on the server before authenticating with Supabase.
- PostgreSQL RLS is the authoritative data-access boundary. Client-side route and menu checks are navigation conveniences only.

## Supabase backend

- Production project: `CODEX SYSTEM` (`oogqvkespiaevnmuvozb`), region `eu-west-1`.
- The current production database has **70 public tables; all 70 have RLS enabled**.
- SQL migrations are stored in `supabase/migrations/`.
- Before applying migrations, compare local and remote history with `supabase migration list`. Never run `supabase db push` while versions are out of sync.
- The Phase 62 audit branch reconciles the local filename for `harden_client_excel_import_idempotency` with the version already recorded remotely. No production schema or business data was changed by that filename correction.

## Production integration status

The following functions were confirmed active in the connected Supabase project at the time of the audit:

- `codex-create-user`
- `codex-username-login`
- `codex-ai-assistant`
- `check-infrastructure`
- `generate-owner-weekly-pdf`
- `test-api-integration`

`codex-automation-engine` is intentionally retired and returns HTTP 410; automation processing is implemented through database event triggers.

The following social OAuth/sync Edge Functions are now **deployed and ACTIVE** in the connected production project:

- `social-oauth-start`
- `social-oauth-callback`
- `social-sync`
- `social-sync-scheduler`

Deployment status is not the same as a live provider connection. The production database currently has one Instagram account in `link_only` state and no matching OAuth connection record; no provider sync has been demonstrated. Meta requires `META_APP_ID`, `META_APP_SECRET`, and `META_GRAPH_API_VERSION`; TikTok requires `TIKTOK_CLIENT_KEY` and `TIKTOK_CLIENT_SECRET`. These must be configured as Supabase Edge Function secrets, then a real provider OAuth connection and sync must be completed before social integrations can be marked production-ready.

The AI assistant requires the `GEMINI_API_KEY` Edge Function secret. Never place service-role or secret keys in Flutter, Web assets, GitHub source files, or client build arguments. Only a publishable/legacy anon key belongs in the client.

## Security notes and open configuration

- Supabase Auth leaked-password protection was reported disabled during the audit. Enable it in the Supabase Dashboard's Auth password-security settings.
- Several `SECURITY DEFINER` functions are intentionally used for guarded permission/RPC operations. Their execute grants and internal checks must be reviewed together; do not change them merely to silence a linter warning.
- Unused-index advisories are candidates for measurement and review, not automatic deletion targets.
- Social provider credentials must be stored as Supabase Edge Function secrets/Vault values, never committed.

## Current verification limits

GitHub Actions runs were blocked before runner startup by the GitHub account's billing/spending-limit restriction. This is an account-level runner-start blocker, not evidence of a Flutter source/build failure. Local native Flutter build/test commands were also blocked by Windows Smart App Control on SDK compiler binaries; Smart App Control should remain enabled. A successful Web, Windows, or Android artifact must not be claimed until the corresponding workflow completes successfully.
