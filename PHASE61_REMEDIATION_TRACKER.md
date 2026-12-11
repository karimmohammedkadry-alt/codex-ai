# CODEX — Remediation Tracker for the Original Seven Phases

Date: 2026-12-12
Repository: `karimmohammedkadry-alt/codex-ai`
Branch: `feat/full-audit-remediation-dec-2026`
PR: #23 (open draft)

## Why this tracker exists

The previous phase reports mixed source implementation with actual runtime verification. This tracker separates verified facts from work that still needs tests, staging, or external setup. No phase is marked 100% complete until its acceptance tests pass.

## Confirmed current facts

- Branch head at the start of the first remediation pass: `36f540c75503e8a0534ac97243ddcdafc22b5a66`.
- Latest verified branch head before this follow-up: `a60b8fca4c30867ff7cc8f3e0d78661fd3eb3487`.
- Supabase project is ACTIVE_HEALTHY.
- Remote migration history contains 76 versions; the branch contains 88 SQL migration files.
- The only remote/local version-name mismatch found was the FK-index migration timestamp. The working branch renames the local file to the already-applied remote version; SQL content is unchanged.
- After that rename, 12 branch migrations remain pending and must be tested on staging before production.
- Public schema currently contains 63 tables and all 63 have RLS enabled.
- Seven Supabase Edge Functions are active in the project. The social OAuth and social sync functions are not among the deployed functions.
- The latest Supabase advisor snapshot reports no performance or health findings. Security findings: 11 authenticated-callable SECURITY DEFINER functions and disabled leaked-password protection.
- Review of all 11 functions shows they fall into two groups: identity/permission helpers required by current RLS policies, and guarded mutation RPCs that contain Owner/permission checks. Blanket revocation would break RLS or current app workflows.
- A new pending migration hardens all 11 functions with an empty search_path. This reduces name-shadowing risk but does not remove the advisor's callable-function warning. The warnings must remain documented until the RLS/function architecture is redesigned and regression-tested.
- Leaked-password protection is intentionally deferred by the Owner and is outside the current phase acceptance criteria.
- Three GitHub Actions workflows were retried. The rerun jobs failed in approximately three seconds with runner_id=0, empty runner name, and zero steps. This is a GitHub runner allocation/infrastructure failure, not a Flutter compiler or test failure. No test/build pass is claimed.
- Vercel preview attempts are currently blocked by the project's daily deployment quota. No new preview or production deployment is confirmed.

## Owner decision and current safe execution boundary

- The Owner explicitly deferred Leaked Password Protection and all social account linking (Facebook, Instagram, TikTok). Do not treat either as a blocker for the current work. At the end of every completed phase, remind the Owner that social account linking is still pending and provide the connection steps when requested.
- Social connection setup reminder: create/configure the Meta developer app and TikTok developer app; add the CODEX OAuth redirect/callback URLs; request the required Page/Instagram/TikTok scopes and complete provider review where required; add provider app IDs/secrets and Supabase URL/service-role credentials only as Supabase Edge Function secrets; deploy the social OAuth/sync Edge Functions; configure the scheduled sync; then connect each account from CODEX Integrations/Social Hub and verify a successful sync. Never put provider secrets in Flutter/client code.

- The Owner explicitly declined creating or using a separate Supabase staging project.
- Therefore, no staging environment is available for migration/integration verification. The 12 pending migrations remain un-applied; do not apply them to production as a substitute for staging.
- Read-only inspection of the live definitions of all 11 flagged SECURITY DEFINER functions confirms their application objects are schema-qualified; `auth.uid()` is explicitly schema-qualified. The pending empty `search_path` hardening migration is consistent with those inspected definitions, but has not been executed or runtime-tested.
- The three GitHub Actions workflows were retried; all four resulting jobs still had zero steps and no downloadable logs. The GitHub runner/infrastructure failure remains unresolved. The Flutter verification and Web/Windows build workflows now also support manual `workflow_dispatch` runs and have explicit job timeouts.
- A Vercel preview build for commit `c379282` did acquire a build machine and exposed a real Dart syntax error in `lib/features/landing/presentation/landing_page.dart`: a missing closing parenthesis in `_productVisual`. The source fix is included in the current follow-up commit; a subsequent build is required to verify it.
- No production setting, schema, function, Edge Function, deployment, or business data was changed in this follow-up.

## Work completed in this remediation pass

4. Added manual dispatch triggers and explicit timeouts to the Flutter verification and Web/Windows build workflows so maintainers can launch checks on the selected branch even when path filters do not match.
5. Updated this tracker and migration reconciliation instructions to reflect the Owner's no-staging decision and deferred security/social setup items.
6. Fixed the missing closing parenthesis in the landing-page product visual that was identified from the actual Vercel compiler log; added a focused landing-page widget regression test. Neither has been executed yet.

1. Corrected the local FK-index migration filename to match the remote applied version. SQL body unchanged.
2. Rewrote `supabase/MIGRATION_RECONCILIATION.md` because its former migration counts and migration-repair command were stale and unsafe for the current remote history.
3. Added a pending migration that hardens search_path on the 11 reviewed SECURITY DEFINER functions without revoking permissions needed by RLS or guarded RPC calls.

## Remaining work by original phase

### Phase 1 — Design System & App Shell
- Run all app-shell/navigation tests.
- Verify desktop, tablet and mobile layouts.
- Verify light, dark and system themes.
- Verify Arabic RTL and English LTR, including tables, dialogs, forms and navigation.
- Fix page-level visual inconsistencies using the existing CodexTheme; do not introduce a second theme system.

### Phase 2 — Dashboard & Sales
- Test dashboard totals against source records and permission-scoped queries.
- Test lead/opportunity create, update, stage changes, assignment, activity history and follow-up.
- Verify all counts and financial values against database data; no decorative/mock metrics.

### Phase 3 — Projects & Collaboration
- Test project lifecycle, phases, QA, bugs, deployments, tasks, comments and chat.
- Test conversation history, search, read receipts, attachment upload/download and private access after staging migration.
- Verify cross-project and cross-user access is denied.

### Phase 4 — ERP & Finance
- Test invoice line calculations, tax/discount/total, payment recording, voiding, overdue state and balance totals.
- Test expense create/edit and contract-to-project flow.
- Verify finance permissions and audit events.
- Treat signature tracking as metadata only, not certified e-signature.

### Phase 5 — Team Management
- Test user/role/permission changes, Owner-only restrictions and last-Owner protection.
- Test attendance check-in/out, manager corrections, employee targets, review/progress and history.
- Verify members cannot modify calculated actuals or other employees' private records.

### Phase 6 — Intelligence & Administration
- Test reports, exports, audit redaction, automation event execution/retries, API integration secret rotation/health checks, infrastructure monitoring, knowledge revisions and AI approval/execution.
- Configure required secrets only in secure project settings.
- Verify all pages enforce server-side permissions and expose honest unavailable/error states.

### Phase 7 — Final QA & Social Connection
- Test all three provider OAuth flows on staging after Meta/TikTok app credentials and approved scopes are configured.
- Deploy social Edge Functions to staging and configure the scheduled sync job.
- Verify Vault isolation, OAuth state expiry/replay protection, revoked tokens, rate limits, partial metrics and daily snapshots.
- Verify platform constraints are shown honestly; TikTok Display API does not provide private reach/retention/watch-time analytics.
- Test all existing workflows end-to-end across supported platforms.
- No production rollout until explicitly approved.

## External/manual blockers

- GitHub Actions runner allocation must recover; rerun CI after runner service is healthy. Manual workflow dispatch is now available.
- Vercel had a prior daily deployment quota rejection, but a later preview did start and exposed a Dart syntax error. The landing-page syntax fix is committed; verify the next preview before claiming the build is healthy.
- Database migrations and live end-to-end integration checks remain blocked by the absence of a non-production database test target. Do not substitute production.

## Release controls

- Do not merge PR #23.
- Do not apply pending migrations to production.
- Do not deploy Edge Functions or the app to production.
- Do not modify production business data.
- Request explicit approval before any of these actions.
