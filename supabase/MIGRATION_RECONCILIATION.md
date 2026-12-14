## Current verified status — 2026-12-14 reconciliation pass

Read-only comparison of the current repository migration directory against Production Supabase history (`oogqvkespiaevnmuvozb`) was repeated after a filename-only reconciliation on `feat/non-social-remediation-2026-12-14`.

- Repository contains **123 SQL migration files**; Production contains **122 recorded migration versions**.
- **121** local files now match Production by both exact version prefix and migration name.
- **16 non-social migration filenames** were reconciled to the exact version/name pairs already recorded in Production. The SQL blob contents were preserved; only Git paths changed. No migration SQL was executed.
- The remaining filename mismatch is `20261213220000_schedule_social_sync_securely.sql` versus Production version `20261213191258` / name `schedule_social_sync_securely`. It was intentionally left unchanged because Social is outside the current work scope.
- One additional local migration, `20261213170000_add_erp_view_permission.sql`, is not recorded in Production. Its `erp.view` and `targets.view` catalog rows and Owner/Admin/Member grants already exist in the live database, but the migration version is absent from history. Do not run it or repair migration history automatically; establish how the live state was applied before reconciling.
- The two-file duplicate version prefix `20261213210000` has been eliminated by the filename reconciliation.

- A non-social hardening migration, `20261214203837_revoke_anon_table_privileges.sql`, revokes direct privileges from `anon` on 18 application tables. It was applied to CODEX SYSTEM Production on 2026-12-14 and its exact generated version is now aligned in the repository. Social tables were excluded.

- `20261214203840_revoke_authenticated_table_ddl_privileges.sql` removes `TRUNCATE`, `TRIGGER`, and `REFERENCES` from the authenticated role on 40 non-Social tables. It was applied to CODEX SYSTEM Production on 2026-12-14 and post-apply catalog verification found no remaining such grants on those tables.
- `20261214203842_enforce_active_account_in_non_social_rls.sql` adds `private.is_active_codex_account()` and updates eligible non-Social public and Storage policies. It was applied to CODEX SYSTEM Production on 2026-12-14. Social policies and the legacy helper were left unchanged.
- Edge Function gateway configuration was audited against actual callers. `codex-username-login` is invoked before a user session exists, while `check-infrastructure` and `generate-owner-weekly-pdf` accept Vault-backed cron-secret requests and also perform their own in-function JWT/role/permission checks for interactive calls. The live Supabase function inventory already reports `verify_jwt = false` for all three endpoints, so no current Production outage was found. The repository's `supabase/config.toml` had omitted these overrides, creating configuration drift and a risk that a future config-driven deployment could re-enable gateway JWT checks and break login/cron calls. The file now explicitly records `verify_jwt = false` for these three functions; this does **not** make their application logic public because each function performs its own authentication/authorization as applicable. No function was deployed or changed in Production.
- Read-only inspection of the live Edge Function inventory confirmed `codex-username-login` v4, `check-infrastructure` v8, and `generate-owner-weekly-pdf` v5 are ACTIVE and have `verify_jwt = false`; the first two function source files exactly match this branch. The live `generate-owner-weekly-pdf` v5 source does **not** match the branch: Production still uses the older in-place upload/delete-and-reinsert flow, while this branch uses unique run paths and the `replace_weekly_owner_report_files` atomic metadata swap with cleanup-after-swap. The branch also includes attendance metrics absent from the live source. This is deployment drift, not a live source change; do not deploy it without the user's explicit approval and a separate release review.

- The live database also has broad default privileges for `anon` on future public tables/functions/sequences under both `postgres` and `supabase_admin`. These defaults were not changed because they are schema-wide and would also affect future Social objects; a separate explicit policy decision is required.

**Safety decision:** migration history remains intentionally non-identical only for the Social filename/version mismatch and the ERP permission migration whose catalog state already exists without a ledger record. The ten reviewed non-Social remediation migrations were explicitly applied to CODEX SYSTEM Production and aligned to their generated ledger versions. Do not run `supabase db push`; first reconcile the two remaining historical exceptions deliberately. No Social migration was applied.

## Historical status — Phase 62 audit branch



- Production Supabase migration history: **109 versions**.
- Local migration files on `phase62/full-system-audit-cleanup`: **109 versions**.
- The local and remote version sets match exactly on this branch.
- The remote version `20261212185021` is named `harden_client_excel_import_idempotency`.
- The local migration file was renamed from `20261212200000_harden_client_excel_import_idempotency.sql` to `20261212185021_harden_client_excel_import_idempotency.sql` to match the already-applied remote version.
- This was a repository filename correction only. No SQL was executed and no production schema or business data was changed by Phase 62.
- Re-check the remote history after merging or rebasing before running any future migration deployment.

**Do not run `supabase db push` when local and remote migration versions do not match.** Resolve version drift deliberately first.

## Historical audit and implementation notes

The sections below preserve earlier audit observations. Some findings were superseded by later implementation entries.

## Excel Import/Export audit note — 2026-12-12

Excel audit is documented in `docs/backend/03_EXCEL_IMPORT_AND_EXPORT.md`. The initial audit found that the importer wrote batch summary and client records without populating the row-level `client_import_rows` table, and that the export UI was not connected to `log_client_export`. Do not treat the current XLSX functionality as a completed company-wide import/export platform.

## Client Excel remediation — 2026-12-12

The migration `20261212172505_atomic_client_excel_import_and_export_audit.sql` was applied to Production after the preceding atomic weekly report migration (`20261212172503`). The RPC writes one row-level result per input row, serializes duplicate checks, and makes same-batch retries idempotent. The Flutter implementation explicitly selects worksheets, previews rows/errors, parses typed Excel cells, downloads error reports, paginates client reads, and exports custom and lifecycle metadata.

SQL regression assertions passed. The production function definitions have empty search_path, authenticated execute is granted, and anon execute is denied. Production clients, import batches, import rows, and export logs remained empty after the rolled-back regression tests. Employee, inventory/product, and finance XLSX import flows are not included.

### Production transactional regression run — 2026-12-12

A temporary owner-authenticated SQL integration test was executed inside an explicit transaction and rolled back:

- A two-row workbook payload with the same client phone/name inserted exactly one client and marked the second row duplicate.
- Two per-row audit records were written for the test batch.
- Repeating the same request with the same batch UUID returned `idempotent_replay=true` and did not insert additional rows.
- `log_client_export('all_clients', ...)` created an audit record during the test transaction.
- A separate anonymous-context transaction confirmed that both import and export-audit RPCs reject unauthenticated callers.
- Both transactions were rolled back. Follow-up Production counts remained clients=0, import batches=0, import rows=0, and export logs=0.

This validates the database transaction, duplicate, idempotency, audit, and anonymous-denial paths. It does not replace Flutter client integration or UI testing.

## Excel parser and atomic import hardening — 2026-12-12

- Switched the app dependency to `excel_plus 2.29.4` to address a shared-string parser failure involving empty/duplicate shared-string entries. A regression XLSX fixture covers this format.
- The idempotency migration adds a post-advisory-lock idempotency recheck and rejects NULL/non-object payloads.
- Production business data was not changed by the regression tests. Flutter release verification remained pending CI.

## Employee / Finance Excel export scope — 2026-12-12

Employee and finance workbook exports were added in the application branch. They paginate records returned by RLS and write an audit row through `log_client_export('report', ...)`. Employee exports omit email. Bulk employee-auth and finance-ledger import are not enabled. Inventory export/import remains blocked until a real inventory schema is approved and deployed. No Production business rows were modified by these UI additions.

### Final database regression after idempotency hardening — 2026-12-12

- Re-ran the owner-authenticated import transaction with a two-row duplicate workbook, a same-batch retry, a NULL payload, and a non-object row.
- Verified one client inserted, one duplicate skipped, two row-audit entries, retry returned idempotent replay, and malformed payloads were rejected.
- Rolled the transaction back. Production counts remained clients=0, batches=0, import rows=0, and export logs=0.
- These SQL tests do not establish that Flutter analyze, Flutter tests, or platform builds pass.


## Additional Edge Function security review — 2026-12-14

- Reviewed the current branch implementation of `test-api-integration`. The endpoint resolves A/AAAA records using DNS-over-HTTPS and rejects detected non-public answers, but the subsequent `fetch()` call resolves the hostname independently. DNS can change between validation and connection (DNS rebinding / TOCTOU), so this is **not a complete SSRF boundary**. Redirects are manual and cross-origin redirects are rejected, but same-origin redirects are revalidated with the same non-pinned DNS design. Do not claim SSRF is fully mitigated. A robust fix requires a transport that connects to a vetted IP while preserving TLS SNI/hostname verification and safe redirect handling; do not replace this with a superficial second DNS lookup.
- Reviewed `codex-username-login`: it maps a username to the account email using the service role, then calls `signInWithPassword` from the Edge Function. Supabase Auth rate limits are enforced by endpoint and, for relevant token operations, may be keyed to the request source IP. Since the password grant originates from the Edge Function runtime, this may aggregate attempts behind the function's egress rather than distinguish end users. The current branch has no application-level per-source/per-username limiter. Do not add a simple account lockout: it could let an attacker deny service to a known employee. A suitable limiter needs a trusted client-IP source, atomic shared storage, privacy-safe keying, progressive throttling, and a deliberate anti-denial-of-service policy.
- Current Supabase documentation describes Auth rate-limit configuration under Authentication > Rate Limits and the Management API. The live project Auth configuration was not retrieved in this audit, so its exact current quotas are **unknown**. Do not state that a particular password-sign-in quota is active without reading the live Auth config.
- Supabase Security Advisor was re-read. It still reports leaked-password protection disabled and nine authenticated-executable SECURITY DEFINER functions. These are warnings, not proof of exploitable defects. The nine RPCs are used by application flows and require per-function authorization review before changing EXECUTE grants.
- Generic external error responses were applied on this branch to `test-api-integration`, `codex-create-user`, `generate-owner-weekly-pdf`, and the outer failure response of `check-infrastructure`. Internal diagnostics continue to be logged or recorded server-side. These source edits have not been deployed or runtime-tested.
- No Production Auth setting was changed. No Edge Function was deployed. No migration was applied. Social files and Social policies remain out of scope.


## Integration test behavior and CI workflow review — 2026-12-14

- `test-api-integration` webhook mode sends a real outbound HTTP `POST` to the configured endpoint with a `codex.integration.test` event and `test: true`. A receiver may still perform real work if it ignores the marker. This is not a side-effect-free connectivity probe. Before using webhook mode against production endpoints, confirm the receiver treats test events as non-production; consider a separately named explicit opt-in in the UI/config before sending test webhooks. No behavior change was made because silently disabling existing webhook tests could break customer integrations.
- The integration secret is stored in the vault before the health URL is validated and before the outbound request completes. This can leave a saved credential even when the check later fails validation or connectivity. The secret remains server-side and is not returned in the response; this is a workflow/UX consistency issue to address with an explicit save-vs-test decision, not evidence of secret disclosure.
- The 405 fallback performs a GET request with `Range: bytes=0-0`; it can still cause server-side effects on poorly designed endpoints. The request is bounded by timeout and response body cancellation, but this is another reason health-check URLs should be dedicated, read-only endpoints.
- Reviewed `.github/workflows/flutter-verify.yml` and `.github/workflows/build-platforms.yml`: both declare `contents: read`, use SHA-pinned third-party Actions, and have job timeouts. The build workflow embeds the Supabase publishable key as a `--dart-define`; this key is designed to be public and is not a service-role secret. No workflow was run or dispatched during this review.
- The live project's exact Auth rate-limit configuration remains unverified because the available project connector does not expose the Auth configuration endpoint. Supabase documentation describes configurable Auth rate limits in Authentication > Rate Limits and via the Management API. An authorized dashboard/API read is required before making claims about the project's actual quotas.
- No Social paths were modified. No Production settings, schema, data, or Edge Functions were changed.


## Account lifecycle and AI / infrastructure function review — 2026-12-14

- `codex-ai-assistant` still returns `String(error).slice(0, 1200)` from its outer catch. Its Gemini provider failure branch also embeds up to 400 characters of provider response text in the thrown error. This contradicts the intended generic external-error boundary and can disclose provider/internal diagnostics. The function also returns aggregated operational context in its success response; the values are constrained by the signed-in user's RLS-visible rows, but this is still a deliberate data-export surface that should be confirmed against the `ai.view` permission policy. No source change was made in this audit pass.
- `codex-ai-assistant` computes totals from fixed-size queries (tasks 1,500; projects 750; opportunities 1,000; payments and expenses 2,000; subscriptions 1,000; targets 1,500) without pagination or a completeness indicator. Once a table exceeds its cap, the assistant silently analyzes only the returned subset. These are not reliable company-wide totals at scale. Replace with bounded server-side aggregate RPCs or deterministic pagination and return explicit completeness metadata; do not simply increase limits indefinitely.
- `codex-create-user` correctly restricts creation to an active Owner, disallows creating another Owner, validates username/password lengths, and rolls back the Auth user when profile insert or audit insert fails. However, rollback deletion results are ignored. If cleanup fails, an orphan Auth identity or partial profile can remain. Add compensating-cleanup logging/alerting and a safe reconciliation path; test failure injection before claiming atomic account creation.
- `codex-username-login` uses a generic invalid-credentials response for unknown, inactive, and wrong-password cases, which is good. There is still no application-level rate limiter, as documented above. The query uses case-insensitive username matching; verify the database has a unique case-insensitive constraint/index so concurrent or legacy duplicate usernames cannot produce ambiguous `maybeSingle()` results.
- The new non-social RLS active-account helper blocks database/storage policy access for inactive users, but this alone does not invalidate already-issued Supabase Auth access tokens. Every Edge Function that uses service-role access or performs privileged work must independently check the caller's active `app_users` row or call an RPC that does so. A complete cross-function inventory and a real token-after-deactivation test are still required before declaring account deactivation immediate across the whole system.
- `check-infrastructure` accepts either a verified Vault cron secret or an authenticated caller with `infrastructure.manage`. The scheduled flag is a workload filter, not an authorization bypass: interactive callers still pass the permission check. The endpoint is bounded to 20 checks per invocation (200 loaded monitors). Its per-monitor error path still returns/stores a truncated raw error message in the result and notifications; verify these diagnostics cannot contain sensitive URLs, headers, or provider details before exposing them to Owner notifications.
- `codex-automation-engine` is a minimal retired stub returning HTTP 410 with no privileged operation; no remediation was indicated by the inspected source.
- No Production Auth settings, schema, data, or Edge Functions were changed. No tests or workflows were run. Social remains excluded.


### Follow-up verification — account status and username uniqueness

- Read-only Production catalog inspection confirms a unique partial index `app_users_username_lower_uq` on `lower(username)` for non-NULL usernames. This prevents case-insensitive duplicate usernames; the duplicate-username concern above is therefore **closed for the current Production schema**.
- Read-only Production function inspection confirms `private.current_firebase_uid()` returns a UID only when the matching `app_users.is_active = true`, and `private.current_codex_role_key()` returns `disabled` otherwise. `private.has_codex_permission()` relies on those helpers. Therefore the general concern that this permission RPC accepts inactive users is **not supported by the live function definitions**; the active-account check is already present in this path.
- This does not prove every Edge Function is protected: functions that perform privileged work through the service role without calling `has_codex_permission` or checking the active profile must still be reviewed individually. The branch-only RLS helper remains a defense-in-depth change, not evidence that the live helper was session-only.


### Non-social Edge Function inventory follow-up — 2026-12-14

- Completed source inventory of all seven non-social Edge Function entrypoints present on this branch: `check-infrastructure`, `codex-ai-assistant`, `codex-automation-engine`, `codex-create-user`, `codex-username-login`, `generate-owner-weekly-pdf`, and `test-api-integration`. The four Social entrypoints were not opened or modified.
- Authorization paths observed: `codex-create-user` requires an active Owner profile; `generate-owner-weekly-pdf` requires an active Owner for interactive requests and a verified cron secret for scheduled requests; `codex-ai-assistant` requires a valid user session and `ai.view`; `test-api-integration` requires a valid user session and `integrations.manage`; `check-infrastructure` accepts a verified Vault cron secret or `infrastructure.manage`. Production helper inspection separately confirms `has_codex_permission` checks active-account status. The username-login endpoint is intentionally pre-session and is the only entrypoint that must expose a public credential exchange.
- A second DNS-rebinding / TOCTOU issue exists in `check-infrastructure`, not only `test-api-integration`: it resolves and rejects non-public A/AAAA answers, but later calls ordinary `fetch(url)`, which can resolve the hostname again. Redirect targets are revalidated but are not IP-pinned either. The 405 fallback also sends GET with a Range header, which is not guaranteed side-effect-free. Both outbound-check functions need a vetted-IP transport with TLS hostname verification and safe redirect handling before SSRF protection can be considered complete.
- `generate-owner-weekly-pdf` uses a hard-coded SHA-256 digest to validate its cron header rather than reading the expected digest from a managed secret store. The raw cron secret is not present in source, so this is not itself proof of secret disclosure, but rotation is coupled to a code change and should be moved to managed configuration. The handler also parses the request with unbounded `req.json()`; add a small request-body cap and strict body-shape validation as defense in depth.
- Historical observation at the time of the initial inventory: `check-infrastructure` exposed truncated exception strings in per-monitor results and Owner notifications. This finding was subsequently addressed by the branch-only hardening recorded below: client-visible/database messages are now generic, while diagnostics are logged server-side.
- `codex-ai-assistant` returns the full RLS-visible aggregate context alongside its answer. This is a deliberate data-export surface under `ai.view`; confirm that this permission is intended to authorize every included metric and that the client needs the raw context. Also replace fixed query caps with complete aggregate semantics or explicit truncation metadata, and make the outer catch generic.
- This source inventory does not prove runtime behavior, Edge Function deployment parity, or immediate invalidation of already-issued access tokens. No tests were run, no function was deployed, no Production setting/schema/data was changed, and Social remains untouched.


### Regression-test coverage review — 2026-12-14

- The repository contains SQL regression scripts for RBAC, username schema/auth prerequisites, Owner deactivation guards, and active-account RLS. The username regression file explicitly states that Auth/Edge Function behavior requires HTTP tests.
- No dedicated HTTP/Deno integration test files were found for the seven non-social Edge Functions. In particular, there is no automated failure-injection coverage for create-user rollback cleanup, no HTTP tests for unknown/inactive/wrong-password login responses or throttling, no tests proving a deactivated user's already-issued token is rejected by every service-role endpoint, and no webhook/health-check side-effect or redirect/DNS-rebinding tests.
- Existing RBAC SQL regression validates Owner/Admin/Member defaults and one Member allow/deny override, but it is not an exhaustive permission matrix across every Edge Function and custom per-user override. Add endpoint-level positive and negative cases for Owner, Admin, Member, inactive user, invalid JWT, missing permission, and allowed custom override where applicable.
- The current automated tests were not run in this pass. The user performs Flutter analyze/tests/builds separately; no Flutter command or GitHub Actions workflow was run or dispatched.


### Follow-up non-social Edge Function hardening — branch-only changes — 2026-12-14

- `codex-ai-assistant`: removed raw provider response text from thrown errors and removed the outer catch's raw exception response. Expected provider 429/403 cases now return controlled user-safe messages; unexpected failures are logged server-side and return a generic 500 response with `Cache-Control: no-store`.
- `check-infrastructure`: per-monitor exceptions are now logged server-side, while database error fields, response results, and Owner notifications receive stable generic error text. RDAP and Certificate Transparency lookup exceptions no longer place raw exception strings into returned details.
- `generate-owner-weekly-pdf`: replaced the source-embedded SHA-256 cron-secret digest with a managed `WEEKLY_REPORT_CRON_SECRET` environment secret (minimum 32 characters), using byte comparison; replaced unbounded `req.json()` with the shared 4 KiB bounded JSON reader and strict optional UUID `report_id` body validation.
- **Deployment prerequisite:** before deploying this version of `generate-owner-weekly-pdf`, configure `WEEKLY_REPORT_CRON_SECRET` in the Edge Function secrets and update the scheduled caller to send the exact same secret in `x-cron-secret`. Until both sides are configured together, scheduled invocations will not authenticate as cron. No live secret was created or changed in this work.
- These are source-level changes only. No Deno/HTTP tests, type checks, function deploys, or Production changes were performed. Review and test the new secret configuration in a disposable project before rollout.
- **Still unresolved:** SSRF/DNS rebinding in both outbound URL-checking functions. A secure fix requires a vetted-IP-pinning egress transport/proxy that preserves TLS hostname verification; the current Edge Function `fetch` path cannot be declared safe merely by another DNS lookup. Application-level login throttling also remains open pending confirmation of a trusted client-IP source and atomic shared rate-limit storage.


### Production Edge Function deployment parity check — read-only — 2026-12-14

- Re-read the live Edge Function inventory and fetched deployed source for the affected functions. Production currently serves `codex-ai-assistant` v7, `check-infrastructure` v8, and `generate-owner-weekly-pdf` v5. The newly hardened branch source is not deployed; live AI/infrastructure source still contains the raw-error patterns that the branch changes remove.
- The new weekly PDF source expects `WEEKLY_REPORT_CRON_SECRET`; the live deployed version still uses the existing embedded digest. The live secret configuration and the scheduled caller's exact header value were not read. Do not deploy the new version until the secret is configured and the scheduled caller is updated and tested together.
- Production inventory currently lists the expected seven non-social function names plus four Social functions. Social function source was not fetched or changed in this pass.
- This was a read-only deployment parity check. No Edge Function deployment, secret read/write, Production schema/data change, or test invocation occurred.


### Shared request parser regression tests — branch-only — 2026-12-14

- Added `supabase/functions/_shared/request_test.ts` with Deno tests for valid object parsing, empty bodies, malformed JSON, rejection of arrays/primitives, declared Content-Length overflow, invalid Content-Length, and streamed-body overflow.
- These tests target the shared bounded JSON reader used by the non-social Edge Functions. They are source additions only: **they have not been executed or type-checked** in this pass. No claim is made that they pass in the hosted Edge Runtime.
- The test file is outside Social directories and does not modify any Social source, configuration, data, or workflows.


### Username-login rate-limit design clarification — 2026-12-14

- Current branch source calls `signInWithPassword` from `codex-username-login` using the legacy `SUPABASE_ANON_KEY`. Supabase's current Auth documentation says token-endpoint requests are IP-rate-limited (documented default: 150 requests per 5 minutes, with bursts up to 30) and supports forwarding an end-user address through `Sb-Forwarded-For`.
- Supabase documents important prerequisites for that forwarding feature: it must be explicitly enabled for the project, and the Auth request must use a Supabase secret API key (the `sb_secret_...` key type); publishable keys and legacy `anon` / `service_role` keys are not supported for this feature.
- Therefore, the current anon-key sign-in call cannot be assumed to preserve the original user's IP for Auth rate limiting. A possible supported design is to configure the project-level forwarding setting, provision a dedicated secret API key as an Edge Function secret, and pass only a trusted client IP in `Sb-Forwarded-For`. This has **not** been implemented: the Production Auth forwarding setting and secret-key availability were not verified, and no project Auth setting or secret was changed.
- Do not copy an arbitrary client-supplied `X-Forwarded-For` value into `Sb-Forwarded-For`. The Edge Function must use a verified gateway-provided client-IP header only after its trust contract is confirmed for the hosted project. Until then, no application-level per-IP limiter has been added.
- Reference: Supabase Auth rate-limit and IP-forwarding documentation: https://supabase.com/docs/guides/auth/rate-limits and https://supabase.com/docs/guides/auth/rate-limits/ip-forwarding.


### SSRF transport feasibility and safe-probe follow-up — 2026-12-14

- Reviewed the official Deno networking API and Supabase Edge Functions runtime documentation. Supabase Edge Functions use a Deno-compatible runtime; Deno exposes `Deno.connect` for TCP and `Deno.startTls` to upgrade an existing TCP connection with a supplied TLS hostname. The Deno API documents certificate hostname verification as enabled by default (`unsafelyDisableHostnameVerification = false`). This provides a technically viable direction for pinning the TCP peer to a previously vetted IP while still verifying the TLS certificate against the original hostname.
- This is **not yet an implemented or runtime-verified transport**. A production-safe implementation still needs bounded HTTP/1.1 response parsing (status/header limits, content-length and chunked framing, timeout/abort cleanup, connection close), correct Host and TLS SNI handling, no connection reuse across hosts, IP-by-IP retry only across the vetted DNS answer set, and redirect revalidation plus fresh pinned connections. The hosted Supabase Edge Runtime's actual TCP permission and behavior must be tested in a disposable project before relying on this design. Do not treat ordinary `fetch()` with a pre-resolved hostname as pinned.
- Removed the 405 fallback GET from both `test-api-integration` and `check-infrastructure`. A GET request with `Range: bytes=0-0` is not guaranteed to be read-only; a 405 response now remains the result instead of causing a second method with possible side effects.
- In `test-api-integration`, supplied integration secrets are now stored only after the configured health URL passes the HTTPS/public-host validation step. This avoids persisting a newly supplied secret when the URL is immediately rejected. A later remote check failure can still leave the secret saved; the UI/API's save-versus-test semantics remain an open product decision.
- The webhook mode still sends a real POST carrying a `test: true` marker. That marker does not guarantee a receiver will suppress side effects. Treat webhook testing as a real delivery and require explicit operator awareness/opt-in before using it against production endpoints.
- These code changes are branch-only. No tests/type checks were run, no Edge Functions deployed, no Production secrets/settings/data changed, and Social remains untouched.
- References reviewed: Supabase Edge Functions overview (https://supabase.com/docs/guides/functions); Supabase Edge Functions TCP support context (https://supabase.com/docs/guides/database/connecting-to-postgres/serverless-drivers); Deno networking and `Deno.startTls` API (https://docs.deno.com/api/deno/network/).

### Phase 1 progress — account-creation rollback observability — 2026-12-14

- Updated the non-social `codex-create-user` Edge Function on the remediation branch. Auth-user cleanup and profile cleanup now inspect returned Supabase errors instead of silently ignoring them.
- When cleanup fails, the function emits a structured server-side diagnostic containing the affected Auth UID, failed stage, and cleanup outcomes; it does not log passwords, tokens, or submitted profile secrets.
- The client response remains generic and does not claim rollback succeeded when cleanup is incomplete. An incomplete cleanup is explicitly marked for manual reconciliation in server logs.
- This improves detection and incident follow-up; it does **not** make Auth + Postgres writes atomic. Failure-injection tests and a durable reconciliation mechanism are still required before this path can be considered fully reliable.
- Branch-only source change. No tests or type checks were run, no function was deployed, and no Production data/settings were changed. Social remains untouched.

### Phase 1 progress — integration credential test consistency — 2026-12-14

- Fixed a credential-flow bug in the non-social `test-api-integration` function: when a caller submits a replacement secret, the function now uses that newly stored value for the outbound test request in the same invocation instead of continuing with the previously loaded vault value.
- This change does not expose the secret in responses or logs. The normal request-size cap and URL validation still apply.
- Branch-only source change. No HTTP tests or type checks were run, no Edge Function was deployed, and no Production secret/data/settings were changed. Social remains untouched.

### Phase 1 progress — AI aggregate completeness signaling — 2026-12-14

- Updated `codex-ai-assistant` to fetch one record beyond each existing dataset cap, retain the original calculation caps, and add per-dataset completeness metadata to the context returned to the model/client.
- If a dataset exceeds its previous cap, the context now marks it incomplete and reports the bounded returned count and cap. The system instruction tells the model to explicitly qualify affected metrics as partial rather than present them as final totals.
- This is a bounded safety/accuracy improvement, not full pagination or server-side aggregation. Complete totals for datasets above the caps remain unresolved and should be addressed with aggregate RPCs or deterministic pagination after query semantics and performance are reviewed.
- Branch-only source change. No Deno/HTTP tests or type checks were run, no function was deployed, and no Production data/settings were changed. Social remains untouched.

### Phase 1 progress — integration diagnostic sanitization — 2026-12-14

- Updated `test-api-integration` so raw exception details are logged server-side and a stable generic error is written to `api_integrations.last_error` and `api_integration_checks.error_message`. This prevents transport/provider exception text from becoming user-visible through database-backed UI surfaces.
- The client already received a generic error message; this change closes the separate database diagnostic exposure path.
- Branch-only source change. No tests or type checks were run, no function was deployed, and no Production data/settings were changed. Social remains untouched.

### Phase 1 progress — explicit confirmation for webhook test delivery — 2026-12-14

- The integrations UI now displays a clear confirmation dialog before any webhook-mode test. It explains that the operation sends a real outbound POST and that the receiver may perform real work even when the payload contains `test: true`.
- The UI sends `confirm_webhook_delivery: true` only after the user explicitly confirms. The non-social `test-api-integration` Edge Function rejects webhook-mode requests without that explicit flag (HTTP 409), so non-UI callers cannot accidentally trigger the delivery by omitting the confirmation.
- Health-check mode is unchanged. This is an explicit-consent safeguard, not a guarantee that the remote receiver will treat the test event as harmless.
- Branch-only source changes. No Flutter analyze/tests/builds or Deno tests/type checks were run; no function was deployed and no Production data/settings were changed. Social remains untouched.

### Phase 1 progress — preserve Auth throttling signal — 2026-12-14

- Updated `codex-username-login` to preserve Supabase Auth HTTP 429 throttling as HTTP 429 to the caller, with a generic wait-and-retry message. Invalid username/password and inactive-account responses remain indistinguishable (401).
- This does **not** add an application-level per-user/per-IP limiter. Supabase documents the password token endpoint default as 150 requests per 5 minutes, IP-based, with bursts up to 30. Because this function calls Auth server-side using the legacy anon key, requests may be aggregated under the Edge Function egress IP. End-user IP forwarding requires a Supabase secret API key and explicit project enablement; neither was configured or changed here.
- Next decision: inspect/confirm the project's Auth IP-forwarding feature and secret-key availability before changing the login credential path. Do not add account lockout keyed only by username because that enables targeted denial of service.
- Branch-only source change. No tests/type checks were run, no Auth settings/secrets changed, no function deployed, and no Production data/settings changed. Social remains untouched.


### Pinned-IP outbound HTTPS transport — branch-only implementation, verification pending — 2026-12-14

- Added `supabase/functions/_shared/pinned_https.ts`. It opens TCP to a literal IP address from the caller's vetted DNS answer set using `Deno.connect`, then upgrades that same socket with `Deno.startTls({ hostname: originalHost })`. The original hostname is retained for TLS SNI/certificate verification; hostname verification is not disabled.
- Updated `test-api-integration` and `check-infrastructure` to pass the validated A/AAAA address set into this transport rather than using `fetch(userUrl)`. Each redirect is re-resolved, revalidated, and connected over a fresh pinned socket. Integration health redirects remain same-origin only; webhook POST redirects are blocked to avoid duplicate side effects. Infrastructure HEAD redirects are revalidated before a new pinned connection.
- DNS resolution now fails closed for failed, truncated, or non-success DNS-over-HTTPS responses. All returned A/AAAA answers must pass the public-address filter; the IPv4 textual form is checked strictly. The transport bounds response headers to 16 KiB, rejects malformed/ambiguous Location headers and interim HTTP responses, limits each connection attempt by timeout, and closes the socket after reading the response headers. It does not consume response bodies because these checks only need the HTTP status and redirect metadata.
- This is a materially stronger source-level design than preflight DNS followed by ordinary `fetch()`; it removes the hostname re-resolution window for the actual outbound connection. However, it is **not yet marked as a closed SSRF finding**: no Deno type-check, unit/HTTP regression suite, or hosted Supabase Edge Runtime invocation has been run. Confirm TCP egress permissions and the behavior of literal IPv4/IPv6 connections plus TLS hostname verification in a disposable Supabase project. Then test DNS rebinding, mixed public/private answers, redirect chains, malformed/oversized headers, timeout cleanup, and webhook redirect suppression.
- Deno's official API documents `Deno.connect` as a TCP connection API and `Deno.startTls` as a TLS upgrade with a hostname option and default hostname verification. Supabase documents that Edge Functions use Deno and support native TCP connections. References: https://docs.deno.com/api/deno/network/ and https://supabase.com/docs/guides/database/connecting-to-postgres/serverless-drivers.
- Branch-only changes. No Edge Function was deployed, no Production setting/secret/schema/data was changed, no tests or workflows were run, and Social remains untouched.


### Non-social Edge Function authorization matrix — source review — 2026-12-14

| Function | Interactive authorization | Scheduled / pre-session path | Review result |
|---|---|---|---|
| `codex-create-user` | Requires a valid session and an active `app_users` row with role `owner`. Only `admin` and `member` can be created. | None | Owner-only restriction is explicit; creation of another Owner is rejected. |
| `codex-username-login` | Pre-session credential exchange; looks up an active username profile before password sign-in. | Public by design because no session exists yet. | Must be protected by rate limiting; Auth 429 is preserved, but no app-level limiter is implemented. |
| `codex-ai-assistant` | Valid user session plus `has_codex_permission('ai.view')`. The live helper path checks active-account status. | None | Permission-based; Owner/Admin/Member defaults and custom per-user overrides remain governed by the live permission catalog. |
| `test-api-integration` | Valid user session plus `has_codex_permission('integrations.manage')`. | None | Permission-based; active status is enforced through the helper path. |
| `check-infrastructure` | Valid user session plus `has_codex_permission('infrastructure.manage')`. | Verified Vault cron secret | Two explicit authorization modes; the scheduled flag does not bypass interactive authorization. |
| `generate-owner-weekly-pdf` | Valid JWT, active account, and role `owner`. | Verified `WEEKLY_REPORT_CRON_SECRET` | Owner-only interactive access; cron is a separate machine identity. Deployment still requires coordinated secret + scheduler configuration. |
| `codex-automation-engine` | No privileged path | Retired endpoint returns HTTP 410 | No active operation to authorize. |

- This is a source-level route matrix, not an exhaustive end-to-end RBAC proof. Existing Owner/Admin/Member defaults and per-user permission overrides must still be tested against each endpoint, including denied permissions, inactive users, invalid JWTs, and custom grants.
- Owner-only endpoints (`codex-create-user` and interactive weekly PDF generation) intentionally require the Owner role rather than a generic permission key. AI, integration, and infrastructure operations use permission keys and therefore may vary by the live Owner/Admin/Member catalog and custom overrides.
- No HTTP tests were run. The source review does not establish the live role catalog's full behavior for every endpoint, nor prove immediate revocation of an already-issued token outside the inspected Edge Function checks.


- Environment check for the required hosted-runtime verification: the CODEX SYSTEM Supabase project currently has only its default `main` branch; no disposable development branch is available. The other listed Supabase projects are inactive or unrelated. I did not create a new Supabase branch/project because branch creation can incur compute charges and requires a separate cost review/confirmation. Do not test this transport against Production.


- Additional retry-safety rule: the pinned transport may try multiple vetted addresses for idempotent `HEAD` probes, but it attempts only the first vetted address for webhook `POST`. It never retries a POST after an ambiguous connection/write/read failure, because the receiver may already have performed the action.


### AI Assistant completeness-count correctness — 2026-12-14

- Follow-up review identified a false-completeness risk: PostgREST may enforce a server-side maximum row count lower than the Edge Function's requested `.limit(...)`. Comparing only the returned array length to the application cap could incorrectly label a dataset complete if the API silently clamps the response.
- Updated all seven AI context queries to request an exact count under the caller's RLS visibility, select/order by stable primary-key `id`, and include `total_visible` in the completeness metadata. A dataset is marked complete only when the exact count is available and does not exceed the calculation cap. A missing exact count is treated as incomplete, never complete.
- The calculations still intentionally use the bounded first page and therefore remain partial above each cap; this change makes the warning more trustworthy but does not implement full pagination or database-side aggregation. The database schema was inspected read-only to confirm UUID primary keys for the seven queried tables. No production rows or schema were changed.
- Branch-only code change. No Deno tests/type checks or AI-provider calls were run.


### SSRF validator follow-up corrections — 2026-12-14

- A post-edit source inspection caught an over-escaped IPv4 regex in both public-address validators. Corrected it to match dotted-decimal IPv4 syntax as intended; without this correction, legitimate IPv4 answers would have been rejected. This was a source review finding, not a runtime test.
- DNS-over-HTTPS parsing is now bounded to 64 KiB per response and 64 answer records. Non-success, truncated, malformed, oversized, or excessive DNS answers fail closed before any destination connection is attempted.
- These corrections are committed to the remediation branch only. Runtime verification is still pending.


### Production migration-ledger reconciliation snapshot — read-only — 2026-12-14

Compared the repository migration filenames on `feat/non-social-remediation-2026-12-14` with the live CODEX SYSTEM `supabase_migrations.schema_migrations` ledger using Supabase's migration listing:

- Repository: 126 migration files; Production ledger: 122 applied versions.
- Three non-social security migrations from this remediation branch are not in the Production ledger:
  - `20261214203837_revoke_anon_table_privileges.sql`
  - `20261214203840_revoke_authenticated_table_ddl_privileges.sql`
  - `20261214203842_enforce_active_account_in_non_social_rls.sql`
  They remain branch-only and were not applied.
- `20261213170000_add_erp_view_permission.sql` is also absent from the Production migration ledger, but a read-only query confirmed that `erp.view` and `targets.view` already exist in `public.permissions` and have true grants for Owner, Admin, and Member. Do not blindly apply this seed migration merely to reconcile the ledger; the catalog state already matches its intended inserts.
- The repository contains `20261213220000_schedule_social_sync_securely.sql`, while Production's ledger has version `20261213191258` with the same migration name `schedule_social_sync_securely`. This is a Social migration and is explicitly out of scope. Do not apply the repository copy: its Vault secret creation and cron scheduling are side-effecting, and the version mismatch requires a separate Social-only reconciliation.
- Production has applied version `20261213191258` for which no matching version-prefixed migration file is present in the branch tree. Preserve this as migration-history drift; do not invent a replacement file or run `db push`.
- This was read-only metadata/catalog inspection only. No Production schema, data, migration ledger, Vault secret, cron job, or Edge Function was modified.

## Phase 2 source remediation — branch-only, 2026-12-14

- Added `supabase/functions/_shared/public_ip.ts` and wired `test-api-integration` plus `check-infrastructure` to the same strict IPv4/IPv6 validator. The validator expands compressed IPv6 before checking special-use ranges; malformed and scoped addresses fail closed.
- Added `supabase/functions/_shared/public_ip_test.ts` with Deno regression cases for public, private, reserved, compressed IPv6, mapped IPv4, and malformed inputs.
- Hardened `pinned_https.ts` timeout handling: the connection attempt is aborted, active sockets are closed, and late-settling attempts close any socket they create. The original hostname remains the TLS verification name while TCP connects to the vetted literal IP.
- Corrected the active-account policy migration predicate to include eligible non-Social `storage.objects` policies as well as non-Social `public` policies.
- These source changes remain on the remediation branch. Deno is unavailable in the review environment; Deno tests/type checks and hosted Edge Runtime tests remain unrun. The SQL regression test remains unexecuted. No Production migration, Edge Function, secret, schema, or data was changed.


## Final non-Social source-review follow-up — 2026-12-14

- Integration UI error surfaces were hardened to avoid showing raw exception/backend error strings in the main user interface; stored integration error details are no longer echoed directly in the integrations list.
- Weekly PDF generation now records a clear server-side error if the post-generation notification update fails, while preserving the already-committed report result.
- Both changes are branch-only. No migrations were applied, no Production data/settings/secrets were changed, and no test or deployment environment was created.


## 2026-12-14 branch-only AI action review hardening

- Added `20261214203845_harden_ai_action_review_and_execution.sql` after the non-Social active-account migration.
- The migration removes authenticated direct UPDATE access to `ai_action_logs`, drops the broad update policy, and constrains client inserts so executable proposals cannot be inserted in an already-approved state.
- Review and execution now use permission-checked SECURITY DEFINER RPCs; reviewer identity is derived from the authenticated session, and execution preserves the original reviewer attribution.
- This migration is branch-only and has not been applied to Production. Do not run `supabase db push` or otherwise apply it until a separate migration review and disposable-environment regression plan are approved.
- No Social tables, policies, migrations, or data are modified by this migration.

## 2026-12-14 CRM activity permission alignment

- Added branch-only migration `20261214203848_enforce_crm_activity_permissions.sql`.
- Aligns `client_activities` RLS with the application's `crm.view`, `crm.manage`, and `crm.delete` checks, preserves assigned-client versus `clients.view_all` scope, and restricts UPDATE to non-ownership columns.
- Not applied to Production. Do not use `supabase db push` until this migration has been reviewed and tested in an explicitly approved disposable environment.
- No Social tables, policies, migrations, or data are changed.

## 2026-12-14 client CRUD permission alignment

- Added branch-only migration `20261214203851_enforce_client_crud_permissions.sql`.
- Replaces legacy client UPDATE/DELETE role checks with `clients.manage`, `clients.update_assigned`, and `clients.delete`; insert policy now explicitly requires an active account and the appropriate create/import permission.
- Replaces the old role-name archive guard with a `clients.manage` check while preserving the assignment-RPC boundary.
- Not applied to Production. No Social tables, policies, migrations, or data are changed.

## 2026-12-14 client assignment target consistency

- Added branch-only migration `20261214203854_restrict_single_client_assignment_to_members.sql`.
- Single-client assignment now uses the same active Member-only target rule as bulk assignment; the Flutter picker filters the directory to Member accounts.
- Not applied to Production. No Social resources are changed.

## 2026-12-14 client assignment visibility scope

- Updated the single-client assignment RPC in `20261214203854_restrict_single_client_assignment_to_members.sql` to require either `clients.view_all` or an existing assignment to the caller.
- Added `20261214203857_scope_bulk_client_assignment_to_visible_clients.sql`; bulk assignment now locks eligible rows and validates the caller's visibility scope before changing assignments.
- Both paths require active Member targets and retain the `clients.assign` permission check. Not applied to Production.

## 2026-12-14 WhatsApp template permission alignment

- Added branch-only migration `20261214203900_enforce_whatsapp_template_permission.sql`.
- Replaces the broad `crm.manage` template write policy with dedicated `whatsapp.manage` policies and prevents updates to creator identity.
- Not applied to Production. No Social resources are changed.


### Production execution and verification — 2026-12-14

This entry supersedes the earlier branch-only status above for the ten non-Social hardening migrations listed below.

- Target confirmed: active Supabase project **CODEX SYSTEM** (`oogqvkespiaevnmuvozb`, `eu-west-1`). This was a Production database, not a preview branch.
- Read-only preflight confirmed every table referenced by the two privilege-revocation migrations exists and has RLS enabled; the required private authorization helpers exist; no anon policies were found on the public schema in the preflight set.
- Ten non-Social migrations were applied in order and each returned success:
  1. `revoke_anon_table_privileges`
  2. `revoke_authenticated_table_ddl_privileges`
  3. `enforce_active_account_in_non_social_rls`
  4. `harden_ai_action_review_and_execution`
  5. `enforce_crm_activity_permissions`
  6. `enforce_client_crud_permissions`
  7. `restrict_single_client_assignment_to_members`
  8. `scope_bulk_client_assignment_to_visible_clients`
  9. `enforce_whatsapp_template_permission`
  10. `restrict_finance_mutation_surfaces`
- The final finance migration initially failed because it referenced `public.has_codex_permission`; Production exposes the helper in `private`. The branch migration was corrected to use `private.has_codex_permission` and `private.is_active_codex_account`, then reapplied successfully. The failed attempt did not create a migration ledger entry.
- Production migration history now records all ten migrations under generated versions from `20261214203837` through `20261214203912`.
- Post-apply catalog verification confirmed the expected AI review insert constraints, CRM activity permission predicates, client CRUD policies, WhatsApp template `whatsapp.manage` checks, invoice-item draft-only policies, and finance column grants. Direct UPDATE on invoice totals/identity fields and payment amounts/identity fields is denied to `authenticated`; only the intended status/date columns are granted.
- The older `20261213170000_add_erp_view_permission.sql` remains unrecorded in the migration ledger, but its permission catalog rows and role grants were already present. It was not replayed or used to rewrite history. The Social migration filename/version mismatch remains intentionally untouched.
- Supabase Security Advisor still reports leaked-password protection disabled and 11 authenticated-executable SECURITY DEFINER functions. These functions are intentional authenticated RPC surfaces with explicit authorization checks and no anon EXECUTE grant in the inspected ACLs; the linter warning is not equivalent to a confirmed vulnerability. Leaked-password protection requires a separate Auth setting change and was not altered.
- This was a Production schema/privilege/RLS change explicitly requested by the user. No Social migration was executed. No Edge Function was deployed. Flutter analysis/tests, Deno tests, and full Owner/Admin/Member end-to-end tests remain unrun.


- Repository migration filenames were aligned to the exact Production-generated versions after application: `20261214203837_revoke_anon_table_privileges.sql`, `20261214203840_revoke_authenticated_table_ddl_privileges.sql`, `20261214203842_enforce_active_account_in_non_social_rls.sql`, `20261214203845_harden_ai_action_review_and_execution.sql`, `20261214203848_enforce_crm_activity_permissions.sql`, `20261214203851_enforce_client_crud_permissions.sql`, `20261214203854_restrict_single_client_assignment_to_members.sql`, `20261214203857_scope_bulk_client_assignment_to_visible_clients.sql`, `20261214203900_enforce_whatsapp_template_permission.sql`, `20261214203912_restrict_finance_mutation_surfaces.sql`. This prevents the local migration runner from treating already-applied migrations as pending.


### Additional Production migration — 2026-12-14

- Applied `harden_client_export_audit_permissions` to Production; Supabase recorded version `20261214204940`.
- The migration updates only `public.log_client_export` and adds type-specific authorization: `client_import_errors` requires `clients.import`; `report` requires `reports.view`. Existing `all_clients` and `assigned_clients` checks remain unchanged.
- Post-apply verification confirmed the exact function definition and ACLs: `anon` cannot execute; `authenticated` can invoke the function subject to the internal permission checks.
- Executed `supabase/tests/client_excel_import_regression.sql` against Production after the migration. It completed successfully with no rows returned and makes no business-data changes.
- Repository migration filename is aligned to `20261214204940_harden_client_export_audit_permissions.sql`; no pending replay for this migration.
