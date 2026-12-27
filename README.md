# CODEX System 2.0

CODEX is a private company-operations platform built with Flutter and Supabase. The application targets Web, Windows Desktop, and Android.

## Product areas

The current Flutter source includes:

- Workspace dashboard and company overview
- Clients, client profiles, assignments, and CRM
- Sales pipeline and sales activity
- Tasks, projects, project lifecycle, and knowledge base
- Finance/ERP, invoices, payments, contracts, and contract-document records
- Team users, attendance, employee targets, chat, and notifications
- Reports, audit logs, settings, and profile
- Automation, AI assistant, infrastructure monitoring, API integrations
- Social accounts, content, campaigns, and analytics screens

A screen being present does not by itself prove that its external provider or production integration is live. See **Production integration status** below.

## Online-only operating rule

- Startup initializes the Supabase client when valid public configuration is present. Client initialization alone does not prove network reachability; login and cloud-data operations require a live connection and surface failures/retry states. No offline workspace or local business-data mode is provided.
- Business data remains cloud-backed through Supabase. Device secure storage is used only for the optional App Lock verifier and attempt throttling, never as an offline business-data store.
- App Lock supports PIN, pattern, and password. Biometric/face/Windows Hello unlock has been removed.

## Production database history and current inventory

- Historical Phase 63 cleanup consolidated 11 duplicate permissive SELECT policy pairs and revoked direct API execution of the trigger-only `notify_task_assignee()` function while retaining its task trigger. At that point, 70/70 public tables had RLS enabled and no table/action/role group had multiple permissive policies.
- Live Production inventory checked on 2026-12-25: **88/88 public tables have RLS enabled**. Treat this as a point-in-time inventory, not a release test.
- The 2026-12-19 inventory also identified 17 authenticated-executable SECURITY DEFINER functions for continued review. Their presence alone does not establish an exploitable vulnerability.
- Migration source for the historical Phase 63 cleanup: `supabase/migrations/20261213210000_merge_duplicate_select_policies_phase63.sql`.

## Current completion roadmap

See [CODEX two-phase completion roadmap](docs/CODEX_TWO_PHASE_COMPLETION_ROADMAP.md) for the active scope covering core business completion followed by AI operations and final readiness.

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
- System roles: **Owner, Admin, Employee**. The existing database role key `member` is presented in the interface as Employee for compatibility.
- Employee departments: **Sales, Marketing, Media**. The existing database key `social` is retained internally for Media so existing accounts are not renamed destructively.
- Multiple active Owners are supported. Owner creation is reserved for a separate privileged provisioning path and is not offered in ordinary user creation.
- Only an active Owner can create Admin/Employee accounts, change their roles, deactivate accounts, and manage per-user permission overrides.
- Account creation uses the `codex-create-user` Edge Function.
- Username login uses `codex-username-login`, which resolves the username on the server before authenticating with Supabase.
- PostgreSQL RLS is the authoritative data-access boundary. Client-side route and menu checks are navigation conveniences only.

## Supabase backend

- Production project: `CODEX SYSTEM` (`oogqvkespiaevnmuvozb`), region `eu-west-1`.
- The latest recorded production inventory has **88 public tables; all 88 have RLS enabled**. CODEX is online-only: the application requires a live Supabase Auth health response before opening the product UI; no offline workspace or local business-data mode is supported.
- SQL migrations are stored in `supabase/migrations/`.
- Before applying migrations, compare local and remote history with `supabase migration list`. Never run `supabase db push` while versions are out of sync.
- Verified on 2026-12-25: the source tree and Production migration ledger each contain **249 entries**, and every migration filename version matches a Production ledger version. Recheck both sides before each future schema change; do not use `supabase db push` to bypass a mismatch.
- The Phase 62 audit branch reconciles the local filename for `harden_client_excel_import_idempotency` with the version already recorded remotely. No production schema or business data was changed by that filename correction.

## Production integration status

The following functions were confirmed active in the connected Supabase project at the time of the audit:

- `codex-create-user`
- `codex-username-login`
- `codex-ai-assistant`
- `check-infrastructure`
- `generate-owner-weekly-pdf`
- `test-api-integration`

`codex-automation-engine` is intentionally retired and returns HTTP 410; its production function was redeployed in Phase 63 to match the repository source. Automation processing is implemented through database event triggers.

The following social OAuth/sync functions were deployed to production in Phase 63:

- `social-oauth-start`
- `social-oauth-callback`
- `social-sync`
- `social-sync-scheduler`

The connected Production project was rechecked on 2026-12-28 and returned **13 ACTIVE Edge Functions** in the current inventory. Relevant AI functions are:
- `codex-ai-assistant`: ACTIVE version 19 (`verify_jwt=true`).
- `codex-ai-agent-runtime`: ACTIVE version 15 (`verify_jwt=true`).
- `codex-ai-automation-worker`: ACTIVE version 3 (`verify_jwt=false`; the worker validates its dedicated request secret itself).

The assistant source supports free-tier provider routing/fallback for OpenRouter, Groq, Cloudflare, and Gemini, gated by the corresponding provider secrets and explicit `CODEX_*_FREE_TIER_CONFIRMED=true` flags. Production secret values cannot be read during this inventory, and a successful model response has **not** yet been verified. The last recorded Agent run failed because no confirmed free AI provider was configured. Do not describe AI Agent execution as production-verified until an authenticated Owner plan-only run succeeds.

`codex-automation-engine` appears as ACTIVE version 9 in Supabase metadata, but both the deployed source and repository source return HTTP 410 with a retired-endpoint response. This is an intentionally retained, non-operational endpoint; the ACTIVE metadata status does not mean it processes automation. Database triggers enqueue automation events. Do not infer that every ACTIVE function is enabled for business use.

Do not treat Meta/TikTok account authorization or provider synchronization as production-ready until their required server-side secrets are configured and a real account connection/sync is tested. Required secrets include META_APP_ID, META_APP_SECRET, META_GRAPH_API_VERSION, TIKTOK_CLIENT_KEY, and TIKTOK_CLIENT_SECRET.

Never place service-role or secret keys in Flutter, Web assets, GitHub source files, or client build arguments. Only a publishable/legacy anon key belongs in the client.

## Security notes and open configuration

- Supabase Auth leaked-password protection is reported disabled. This is an existing setting finding and is intentionally excluded from this remediation scope per project-owner instruction.
- Several `SECURITY DEFINER` functions are intentionally used for guarded permission/RPC operations. The 2026-12-23 metadata review found 82 such functions across `public` and `private`, zero executable by `anon`, zero without a fixed `search_path`, and 39 executable by `authenticated` across both schemas. Supabase's public-schema linter reports 32 authenticated-executable warnings; review grants and internal guards together rather than revoking them blindly.
- Unused-index advisories are candidates for measurement and review, not automatic deletion targets.
- Social provider credentials must be stored as Supabase Edge Function secrets/Vault values, never committed.

## Current verification limits

Flutter analyze, Flutter tests, and platform builds were intentionally not run in the Phase 63 completion pass, per the project owner's instruction. No successful Web, Windows, or Android artifact is claimed. The current `pubspec.lock` contains entries for `cryptography` and `flutter_secure_storage`. Dependency resolution and platform builds remain unverified in this completion cycle.
