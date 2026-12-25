# CODEX — Stage 3 Comprehensive Review & Defect Register

**Date:** 2026-12-21  
**Reviewed branch:** `codex/phase1-core-redesign-ai-foundation`  
**Reviewed commit:** `d19c9a565de36d17eec6c7a6b350cea8b33d48d2`  
**Supabase Production project:** `oogqvkespiaevnmuvozb`

## 1. Scope and evidence collected

- Read the current branch tree: 465 tracked files; recursive tree was not truncated.
- Read `pubspec.yaml` and `analysis_options.yaml`. Project requires Dart >=3.13.0 and Flutter >=3.44.0; the verification workflow pins Flutter 3.50.3.
- Enumerated 20 Dart test files: 64 test/testWidgets cases and 304 expect calls by source count. This is a source inventory, not a test pass result.
- Read all 20 test files or relevant complete contents; reviewed app shell, route access policy, theme tokens, login, loading skeleton, dashboard and representative module tests.
- Read three GitHub Actions workflow definitions. The Flutter verification workflow runs `flutter analyze` and `flutter test`; it is configured for workflow_dispatch, pushes to `main`, and PRs targeting `main`. There are currently zero Actions runs for the development branch.
- Checked the Production migration ledger: 173 entries. The branch contains 173 SQL migration files. The last two source filenames do not have the same timestamp strings as their corresponding final ledger versions, so reconcile by migration name and resulting DDL before release; do not infer missing migrations from timestamp strings alone.
- Checked Production Edge Function inventory: 11 functions reported ACTIVE, including assistant v8, username login v7, and OAuth callback v2.
- Read Supabase issues/advisors: no critical-severity finding was returned; warning/info findings are listed below.
- Read-only permission catalog query: 75 distinct permission keys across 200 role-permission rows. The Dart permission mapper contains 76 keys; `reports.owner_weekly` is the one key not present in role_permissions. The application treats owner as all-access and Admin/Member default as denied; confirm this is intentionally owner-only and not intended to be delegated.
- Read-only active role counts: 2 Owners, 1 Admin, 0 active Members.

## 2. Confirmed findings

### ST3-001 — Stale desktop sidebar color assertion

- **Severity:** Medium (test suite blocker when executed)
- **Location:** `test/app_shell_test.dart`
- **Evidence:** desktop shell test explicitly searches for `Color(0xFF07172D)` and calls the sidebar “premium navy”. Current `lib/core/theme/codex_theme.dart` defines `CodexColors.navy = Color(0xFF080A0F)` and `CodexColors.sidebar = navy`, matching the approved CODEX black palette.
- **Impact:** the test is asserting an obsolete visual token and is expected to fail against current source.
- **Disposition:** fix the stale test in Stage 4; do not revert the approved theme to satisfy an outdated assertion.
- **Execution status:** not run; source-level contradiction confirmed.

### ST3-002 — Profile test contains a tautological assertion

- **Severity:** Low (false confidence in coverage)
- **Location:** `test/profile_module_test.dart`
- **Evidence:** `expect('sessionUserProvider', contains('sessionUserProvider'))` compares a string with itself and does not inspect the profile implementation or prove that mutations are scoped to the active Supabase user.
- **Impact:** test name claims a security property that is not actually tested.
- **Disposition:** replace with a behavior test using mocked/fake repository and authenticated session identity in Stage 4.

### ST3-003 — Major module integration coverage is absent

- **Severity:** High (release confidence gap)
- **Evidence:** the current 20 test files cover authorization policy, app shell/login, loading/header, dashboard, small client/CRM/task domain behavior, Excel codecs, settings defaults, and app-lock configuration. There are no dedicated test files for Sales Pipeline/atomic quote-invoice/payment flows, Projects/dependencies, Social OAuth/publishing/sync, Attendance/shift scheduling, Contracts, AI agent approval/execution/memory, Automation, Knowledge, Integrations, Infrastructure, Audit Logs, or employee permission-template UI/data workflows.
- **Impact:** critical business paths and integration boundaries currently have no dedicated automated regression suite in the repository test tree.
- **Disposition:** create focused unit/widget/repository/RPC contract coverage in Stage 4. Runtime integration tests require a safe isolated target; do not use real Production customer data.

### ST3-004 — Permission catalog contains one app-only key

- **Severity:** Low / confirmation required
- **Location:** `lib/core/security/access_policy.dart` vs Production `public.role_permissions`
- **Evidence:** 76 Dart permission keys vs 75 distinct database keys. Only `reports.owner_weekly` is missing from the role-permission catalog. Current client-side Owner policy bypass allows Owner; non-Owner defaults deny it.
- **Impact:** likely intentional Owner-only behavior, but template/delegation expectations are not proven from this count alone.
- **Follow-up evidence:** the Production permission function grants Owner all permissions and otherwise fails closed when no role default exists; the three department rows for this key are all explicitly false. The Reports page additionally requires both `viewOwnerWeeklyReports` and `policy.role == CodexRole.owner` before loading Owner weekly reports.
- **Disposition:** **Not a defect under current behavior.** Keep this permission Owner-only; retain the explicit role check. The missing role-default row is consistent with the Owner-only intent.

### ST3-005 — Migration ledger timestamp labels differ from final source filenames

- **Severity:** Medium / reconciliation required
- **Evidence:** source files `20261220200000_expose_authenticated_codex_permission_check.sql` and `20261220203000_secure_oauth_owner_revalidation_and_login_rate_limits.sql` correspond to the final two ledger entries whose versions are `20261220200643` and `20261220201525`. The total source SQL file count and ledger entry count are both 173. The resulting permission wrapper and private login rate-limit objects were previously verified in Production.
- **Impact:** a naive timestamp-only reconciliation would incorrectly label these migrations pending or missing.
- **Disposition:** reconcile by migration name and resulting database definitions in Stage 3; do not reapply either migration.

## 3. Production findings (read-only)

Supabase Advisor returned these current groups:

| Finding | Count | Assessment |
|---|---:|---|
| Leaked Password Protection Disabled | 1 | Plan limitation on current Free plan; accepted constraint, remains a security warning. |
| Authenticated SECURITY DEFINER functions | 26 | Previously reviewed as guarded application RPCs with internal checks and empty search_path; retain individual review evidence. Do not blanket-revoke. |
| Multiple permissive Attendance SELECT policies | 3 | Performance warning on attendance schedule days, shift assignments, and shifts; no privilege bypass established by this warning alone. |
| RLS enabled without policy | 1 | Private `codex_login_rate_limits`; expected private/service-role-only design, not an exposed public table. |
| Unindexed foreign keys | 20 | Performance findings requiring workload-aware review. |
| Unused indexes | 119 | Informational; do not drop based solely on a new/low-traffic project's advisor snapshot. |

Current role defaults queried read-only: Owner has `audit.view`, Admin and Member do not; Admin has no `users.manage`, `finance.manage`, or `ai.view`; Member has no `social.create` or `social.publish`. Active Production accounts remain 2 Owners, 1 Admin, 0 Members.

## 4. Test execution status and blockers

- **Flutter test execution:** NOT RUN.
- **Flutter analyzer:** NOT RUN.
- **Builds:** NOT RUN.
- **Device/browser smoke tests:** NOT RUN.
- The current execution container has no Flutter or Dart executable and no checked-out repository; therefore local execution is unavailable in this session.
- The repository's verification workflow is available but its configured triggers are manual dispatch, push to `main`, and PR to `main`. There are zero runs for this development branch. The available GitHub integration exposes workflow-run reads/logs and reruns, but no workflow-dispatch action. No PR or main-branch push was created just to trigger CI.
- The Android APK workflow labels its output a test APK but passes `APP_ENV=production` and the Production Supabase URL/key. Do not use that APK as a safe test environment or perform test writes against Production.
- The user has declined a separate test environment. Any test requiring isolated Supabase state or third-party OAuth test credentials must remain blocked until an approved safe target exists.

## 5. Stage 3 status

**Status: In progress — source/Production inventory and first defect discovery pass completed; executable verification remains blocked.**

Next Stage 3 work:
1. Continue source-level route/permission/data-flow review across Sales, Social, Finance, Attendance, AI, Automation, and integrations.
2. Reconcile migration names to actual Production function/table definitions and capture CORS frontend-origin evidence.
3. Review each authenticated SECURITY DEFINER function's body and permission checks; retain the existing no-blanket-revoke rule.
4. Obtain a safe way to run the existing Flutter verification workflow on this development commit without pushing to `main` or creating a PR; otherwise request the user to run the workflow manually and provide its run URL/logs.
5. Produce a complete prioritized defect register before Stage 4 fixes.

## 6. Safety and release boundaries

- No Production writes, migrations, Edge Function deployments, OAuth round-trips, login attempts, or customer-data test operations were performed during this review.
- No GitHub PR, merge, main push, Vercel build/deployment, or release action was performed.
- No backup was created; the user's Free-plan/no-backup decision remains in force and restore readiness remains unverified.
- Logs were not changed in this review.

### ST3-000 — AppShell page-transition helper references an undefined BuildContext

- **Severity:** Critical (compile/analyzer blocker)
- **Location:** `lib/app/app_shell.dart:41-42`
- **Evidence:** `AppShell` extends `ConsumerWidget`, but `_pageTransition(Widget child, String location)` reads `MediaQuery.of(context)` without declaring a `BuildContext context` parameter or a context field. The helper is invoked from three places in `build` (around lines 286, 312, and 318), but the build method's local `context` is not in scope inside this separate instance method.
- **Impact:** Dart analyzer/compiler should report an undefined name for `context`; this is expected to block the Flutter verification workflow before test execution.
- **Disposition:** Stage 4 must pass the current build context into this helper (or derive reduced-motion in build and pass the boolean), then run analyzer/build/tests. Do not mark fixed until analyzer confirms.
- **Execution status:** source-level compile blocker confirmed; analyzer not run because Flutter SDK is unavailable in this execution environment.


### ST3-006 — Test inventory and CI trigger constraints

- **Severity:** Medium (verification process gap)
- **Evidence:** source inventory contains 20 test files, 64 test/testWidgets cases, and 304 `expect` calls. The verification workflow pins Flutter 3.50.3 and runs `flutter analyze` plus `flutter test`, but only on manual dispatch, pushes to `main`, and pull requests targeting `main`. No workflow run exists for the current development branch.
- **Impact:** branch changes have not been automatically analyzed or tested. A manual workflow dispatch is not exposed by the connected GitHub actions in this session.
- **Disposition:** keep tests/build/analyzer unverified until the workflow is run on this exact commit through an approved route. Do not push to main or create a PR just to trigger CI.

### ST3-007 — Deployed Edge Function source differs from the development branch

- **Severity:** High (release/source-of-truth reconciliation required)
- **Evidence:** read-only `get_edge_function` content was compared with the matching branch `index.ts` for all 11 active Production Edge Functions. Six matched exactly. Five did not:
  - `social-sync` v1: Production code does not import the shared `system_logger.ts`; branch source does.
  - `check-infrastructure` v8: Production code does not import the shared `system_logger.ts`; branch source does.
  - `generate-owner-weekly-pdf` v5: Production code lacks attendance metrics now present in branch source.
  - `codex-create-user` v4: Production allowlist contains three Vercel origins, while branch source contains only `https://codex-system-three.vercel.app`. A future deployment from this branch could narrow the allowed-origin set and break other existing frontends.
  - `codex-ai-assistant` v8: two-character escaping difference in the prompt separator around the inserted context/user prompt; determine whether this is intended or accidental before deployment.
- **Exact matches observed:** `social-oauth-start` v1, `codex-automation-engine` v4, `codex-username-login` v7, `social-sync-scheduler` v2, `social-oauth-callback` v2, and `test-api-integration` v5.
- **Impact:** the Git branch is not an exact source mirror of the deployed Edge Function inventory. Blindly redeploying every branch function could alter production behavior, especially the create-user CORS allowlist.
- **Disposition:** reconcile each mismatch individually in Stage 3/4. Preserve all three existing production origins unless the actual frontend/domain inventory proves an origin obsolete. Do not redeploy any function as part of this review; production function changes require separate explicit approval.
- **Execution status:** read-only source comparison complete; no function was modified or deployed.


## 4. Additional source review pass — user department mapping

- Reviewed the employee creation/edit controls in `lib/features/users/presentation/users_page.dart` against `supabase/functions/codex-create-user/index.ts`.
- The UI stores the Media department under the internal key `social`; the Edge Function accepts `sales`, `marketing`, and `social`. The label mapping renders `social` as “Media — الميديا”. This is an intentional internal-key/display-label mapping, **not a defect**; do not rename the persisted value without a coordinated database and permission migration.
- The AppShell transition helper remains a confirmed compile blocker in the current source blob `a0dc5beef84e510a0dd6359647302eb7b2124fbb`. Its declaration and call sites were rechecked: line 41, line 286, line 312, line 318. The helper still references `context` without accepting it. Stage 4 should resolve this by passing a reduced-motion boolean or a valid build context into the helper.
- No source code, Production data, Edge Functions, migrations, secrets, or deployment settings were changed during this review pass.
- Flutter analyzer, tests, and build remain unexecuted. This pass is source inspection only.


## 5. Source review pass 3 — client authorization and account creation

### Confirmed findings
- `test/profile_module_test.dart` contains a policy test that only checks the length of two hard-coded strings and a scope test that checks whether the literal text `sessionUserProvider` contains itself. These are tautological/static assertions; they do not exercise password validation or verify that profile mutations use the signed-in user. Mark as a test-quality defect, not proof that the underlying profile flow is broken.
- `AccessPolicy` explicitly documents itself as client-side navigation hints only; Supabase RLS remains authoritative. This distinction must remain in the security review. A hidden route or client policy result is not backend authorization.
- `manageUsers` is explicitly Owner-only in the client policy, including when a stale or injected override is present. This is a positive source-level guard; still requires backend/RLS verification.
- The `codex-create-user` source currently allows only `https://codex-system-three.vercel.app` as an origin and requires an active Owner. This is a source fact only. Do not label the origin list as a defect until the actual production frontend hostname and deployed function source are compared again; the previous production comparison indicated multiple origins and must be reconciled before any deployment.
- The UI and Edge Function agree on Member department keys `sales`, `marketing`, and `social`; `social` is displayed as Media. No schema change recommended.

### Review boundaries
- No changes to application source, database, deployed functions, secrets, OAuth connections, or Vercel.
- No Flutter build, analyzer, or tests executed.
- Account creation is not to be exercised against Production.


## 6. Source review pass 4 — Sales, invoicing, collections and reversals

### Positive controls verified in source
- Sales opportunity owner/stage changes route through `update_codex_sales_opportunity`, which rechecks active account and `sales.manage` server-side, validates stage values, and locks the opportunity row before updating.
- Quote creation and quote-to-invoice conversion use atomic PostgreSQL RPCs. The reviewed RPC source checks active account and the relevant `sales.manage` / `finance.manage` permission, validates client and line items, and creates parent plus items in one transaction.
- Payment recording uses `record_client_invoice_payment`; the later integrity migration requires an active account, `finance.manage`, positive amount rounded to 2 decimals, locks the invoice row, rejects overpayment, and updates payment + invoice balance transactionally.
- Reversal requests serialize on a payment advisory lock, lock the invoice row, and reject cumulative pending/completed reversal amounts above the original paid amount. Reversal approval rechecks active account and `finance.manage`, locks reversal/payment/invoice rows, and updates the internal ledger. UI copy correctly states this is an internal accounting reversal, not an external money transfer.
- Receipt storage is private with a 10 MB limit and an allow-list of PDF/JPEG/PNG; failed receipt-row insertion triggers removal of the just-uploaded object in the client flow.

### ST3-007 — Payment/reversal amount UI accepts precision rejected by server
- **Severity:** Medium (usability / avoidable transaction rejection)
- **Location:** `lib/features/invoices/presentation/client_invoices_page.dart`, `_PaymentDialogState` and `_ReversalDialogState`.
- **Evidence:** both dialogs parse a double and validate only positive amount / available balance. The database payment RPC explicitly rejects values not equal to their 2-decimal rounding; the reversal RPC also requires a 2-decimal amount. The text fields allow decimal input without limiting or validating decimal places.
- **Impact:** a user can enter a value such as 10.999, pass the UI validation, and receive a database error rather than a clear field-level validation message.
- **Disposition:** Stage 4 should validate at most two decimal places in both dialogs and show an inline validation message. Do not round silently because that changes the amount the user intended.

### ST3-008 — Contract creation uses a check-then-insert duplicate guard
- **Severity:** Medium / schema confirmation required
- **Location:** `lib/features/sales/presentation/sales_pipeline_page.dart`, `_createContractFromQuote`.
- **Evidence:** the client first queries `client_contracts` for a matching `contract_number`, then performs a separate insert. The reviewed sales-foundation migration defines `sales_quotations.quote_number` as unique but does not define a unique constraint for `client_contracts.contract_number`. The source-level pre-check alone is not concurrency-safe.
- **Impact:** two concurrent requests may both pass the pre-check and create duplicate contracts unless another database migration/schema constraint enforces uniqueness.
- **Disposition:** inspect the actual Production table constraints/indexes read-only before classifying as a confirmed data-integrity defect. If no unique constraint exists, Stage 4 should add a server-side atomic conversion RPC and a unique constraint only after an approved migration plan; do not modify Production during review.

### Review boundary
- Source and migration files only. No financial transactions, customer records, production migrations, or deployed functions were changed or exercised.
- Flutter build, analyzer and tests remain unexecuted.


## 7. Source review pass 5 — Social Hub, OAuth, sync and content lifecycle

### Positive controls verified
- OAuth start authenticates the caller, checks `social.manage`, and reads the selected account through the caller's RLS context.
- OAuth state uses 32 random bytes, stores only a SHA-256 hash, expires after 10 minutes, and callback atomically consumes it once.
- OAuth callback revalidates the initiating CODEX user and `social.manage` before provider token exchange/persistence.
- Provider credentials are stored in Supabase Vault through service-role-only RPCs; client roles have no direct access to OAuth state/token-reference tables.
- TikTok authorization uses PKCE (S256); the sync worker refreshes TikTok access tokens and stores refreshed credentials through the Vault RPC.
- Social content CRUD and lifecycle transitions have granular permissions. Direct client updates are restricted to non-lifecycle columns; a guarded RPC uses row locking and validates transitions and future schedule times.
- Manual publish status is explicitly disclosed in the UI as an internal CODEX status change, not an actual provider publish.

### ST3-009 — Deactivated social accounts remain eligible for scheduled sync
- **Severity:** Medium
- **Location:** `lib/features/social/presentation/social_account_dashboard_page.dart` `_deactivate`; `supabase/functions/social-sync-scheduler/index.ts`; `supabase/functions/social-sync/index.ts`.
- **Evidence:** deactivation sets `social_accounts.is_active=false` only. The scheduler selects every `social_provider_connections` row with `connection_status='connected'` without joining/filtering active accounts. The service-role sync path then loads the account by ID without requiring `is_active=true`.
- **Impact:** an account hidden/deactivated by the user can continue receiving scheduled provider API requests and token refreshes every six hours.
- **Disposition:** Stage 4 should exclude inactive accounts in the scheduler and independently reject inactive accounts in the sync worker. Preserve account history and Vault credentials; do not delete or revoke tokens as part of this fix unless separately approved.

### ST3-010 — OAuth callback does not recheck account active state
- **Severity:** Low / Medium
- **Location:** `supabase/functions/social-oauth-callback/index.ts`.
- **Evidence:** callback rechecks the initiating user's active state and `social.manage`, and verifies account ID/provider, but the account lookup does not require `is_active=true`.
- **Impact:** if an account is deactivated while the user is completing provider consent, callback can still persist credentials and mark it `oauth_connected`.
- **Disposition:** Stage 4 should require active account state before token exchange and again before persistence, without deleting existing account data.

### ST3-011 — Scheduled content is not dispatched to social providers
- **Severity:** Product capability gap / launch blocker if actual publishing is in launch scope
- **Location:** `lib/features/social/presentation/social_content_page.dart`; `supabase/functions/social-sync-scheduler/index.ts`.
- **Evidence:** the UI's publish action calls `transition_codex_social_post` and explicitly says it only records the post as published inside CODEX. The scheduler invokes `social-sync`, which reads account/post/insight data and stores metrics; no provider publishing endpoint or scheduled-post dispatch path is present in the reviewed worker.
- **Impact:** content scheduling currently means internal planning metadata; it does not guarantee that a post will be published to Facebook, Instagram or TikTok at the scheduled time.
- **Disposition:** product decision needed during Stage 4/launch-scope reconciliation. Do not label scheduled content as provider-published or claim auto-publishing. Implement only provider-supported publishing capabilities, with explicit per-platform permission/scope validation and safe retry/idempotency.

### ST3-012 — Scheduled sync runs serially with a global 120-second cron request timeout
- **Severity:** Medium / scale-dependent
- **Location:** `supabase/functions/social-sync-scheduler/index.ts`; migration `20261213191258_schedule_social_sync_securely.sql`.
- **Evidence:** scheduler awaits each account sync sequentially; each individual request may wait up to 90 seconds. The database cron's `net.http_post` timeout is 120 seconds for the entire scheduler invocation.
- **Impact:** with multiple slow accounts, the scheduler request can exceed its global timeout before processing all connected accounts. Later accounts may be skipped or the scheduler invocation may terminate without a complete summary.
- **Disposition:** Stage 4 should move to bounded concurrency or enqueue per-account jobs with independent execution/retry tracking. Preserve per-account isolation and avoid unbounded parallel calls.

### Review boundary
- This was source/migration inspection only. No OAuth round-trip, provider API request, social sync, scheduled job, account status, token, or Production record was modified or exercised.
- No deployed Edge Function was changed. No Flutter build, analyzer, or tests were run.


## 8. Source review pass 6 — Provider data completeness

### ST3-013 — Facebook and Instagram post sync does not follow pagination
- **Severity:** Medium (data completeness)
- **Location:** `supabase/functions/social-sync/index.ts`, Facebook `/{page-id}/posts` and Instagram `/{ig-id}/media` fetch paths.
- **Evidence:** both requests specify `limit: "100"` and process only the returned `data` array. Neither path follows the provider's paging cursor/next URL. TikTok, by contrast, explicitly paginates up to five pages and returns a partial warning if more data remains.
- **Impact:** accounts with more than 100 available posts/media will have only the first page imported; older content and its metrics remain absent without a partial-sync warning. This can make the CODEX historical content and analytics view incomplete.
- **Disposition:** Stage 4 should implement bounded pagination for Meta providers, preserve provider rate limits, and report whether older records remain. Define a deliberate historical lookback/window and persist a continuation cursor if needed; avoid unbounded full-history pulls on every six-hour sync.

### Additional verified metric semantics
- Provider metric rows explicitly distinguish `daily_period` from `lifetime_snapshot`; TikTok cumulative counters are not labelled as daily increments.
- Facebook account insights cover a rolling 90-day period. Provider API errors on optional insights are surfaced as partial sync warnings, while post fetch failures fail the run.


## 9. Source review pass 7 — Attendance and shift scheduling

### Positive controls verified
- Self check-in is constrained by a database trigger: active CODEX user, own employee UID, current Cairo business date, server-time window, status/source restrictions, and server-authored audit timestamps.
- Self check-out is constrained by a separate trigger: only own record, one-time check-out, no modification of the original attendance fields, and server-time window.
- Manager corrections use the `attendance.manage` path; the DB trigger is the authority, not UI visibility.
- Shift assignment overlap is serialized with a transaction-scoped advisory lock keyed by employee UID, then checked using date-range overlap.
- Schedule days are server-generated from active assignments/shifts, have unique employee/date identity, and preserve immutable schedule snapshots.
- Attendance-derived late/worked-minute metrics are maintained by a server-side trigger. The schedule migration explicitly excludes overtime, break deductions and Leave Management, consistent with the current scope.

### ST3-014 — Shift assignment and schedule generation are separate transactions
- **Severity:** Low / Medium (workflow atomicity)
- **Location:** `lib/features/attendance/presentation/attendance_shifts_page.dart`, `_createAssignment`.
- **Evidence:** the client inserts an `attendance_shift_assignments` row, then makes a separate RPC call to `generate_attendance_schedule_days`. If generation fails, the assignment insert has already committed and remains active without the intended schedule snapshots. The UI itself warns the operator to review assignments before retrying.
- **Impact:** partial setup can leave a valid assignment with missing schedule rows; retries may require manual inspection and could create confusion about which period was generated.
- **Disposition:** Stage 4 should introduce one server-side transaction/RPC that validates, inserts the assignment, and generates the bounded schedule atomically, or provide an explicit compensating rollback with audit evidence. Do not delete existing assignments or schedules automatically during review.

### Scope notes
- Shift schema intentionally disallows overnight shifts in this release.
- No payroll, overtime, break deductions, or Leave Management were found in the reviewed schedule metrics migration.
- Review was source/migration inspection only; no attendance rows, schedules, employees, or Production data were changed or exercised.


## 10. Source review pass 8 — AI Agent runtime and Automation engine

### Positive controls verified
- AI runtime authenticates the bearer token with Supabase Auth and uses a server-only service-role client only for internal run/trace persistence; caller permissions and data reads use the authenticated user client/RLS.
- Tool keys are code-owned allowlisted definitions. Database configuration can enable/disable a known tool and add approval requirements, but cannot introduce executable code or SQL. Unknown tool keys and permission-key mismatches are rejected.
- Input schemas reject unknown properties and validate declared string/integer constraints, enumerations, date-time formats and bounds.
- Agent access checks active employee, AI view permission and department scope; each configured tool's required permission is rechecked before planning and again before execution.
- Memory reads are scoped to shared memory plus the requesting employee's own memory under RLS. Memory values are explicitly treated as untrusted context in the model prompt. DB trigger verifies source run belongs to the same Agent and memory owner.
- Plan snapshots hash tool inputs; execution verifies the stored input digest and tool identity before acting. Approval must post-date the finalized plan; review RPC locks run and pending approval rows.
- Run execution is claimed with a queued-to-running conditional update. Cancellation and task creation serialize on the same run row; task creation is atomic and retry-safe for the same tool call.
- The supported tool registry currently includes read-only aggregate summaries plus one mutating action, `tasks.create`; task creation is constrained to the requesting employee, not arbitrary assignees.
- Automation rules are validated against six supported trigger events and three action types; execution is capped at five actions per rule in the current engine. Unsupported action types fail. Function execution is revoked from public/anon/authenticated; it is invoked internally by database triggers.

### ST3-015 — Automation actions execute synchronously inside the originating database transaction
- **Severity:** Medium (scale/latency risk)
- **Location:** `public.process_codex_automation_event`, called by `public.capture_codex_automation_event` triggers; migration sequence `20261210010358` then `20261210010541`.
- **Evidence:** the queue-based enqueue trigger is explicitly removed in `20261210010541`; the replacement trigger calls `process_codex_automation_event` directly. The function loops through every active matching rule and executes notifications/task inserts inline before the originating business transaction completes.
- **Impact:** a busy event with many matching rules/actions can extend client/project/task/payment/contract write latency and hold locks longer. There is no independently retryable queued worker in the current path.
- **Disposition:** Stage 4 should consider a bounded transactional outbox/queue with idempotent event keys and worker retries, while preserving atomic event capture and audit history. Do not switch engines or apply a Production migration during review.

### ST3-016 — Automation rule editor exposes only one action and no condition builder
- **Severity:** Product capability gap (not a data-integrity defect)
- **Location:** `lib/features/automation/presentation/automation_page.dart`.
- **Evidence:** the editor always saves `conditions: {}` and `actions: [action]`, while the database engine supports condition matching and up to five actions.
- **Impact:** operators cannot configure conditional or multi-action workflows from the current UI, despite the database supporting those capabilities.
- **Disposition:** Stage 4/feature scope should decide whether to expose a safe condition builder and ordered multi-action editor. Server-side validation remains mandatory.

### Review boundary
- This was source/migration inspection only. No AI prompt was submitted to Gemini, no Agent run was created/executed/cancelled, no automation rule/event was run, and no task/notification/employee data was changed.
- No deployed functions, Production schema/data, secrets, OAuth, builds, analyzer or tests were changed/run.


## 11. Source review pass 9 — CODEX AI Assistant analytics and approved actions

### Positive controls verified
- Assistant endpoint validates the Supabase bearer session and checks `ai.view` through the authenticated user client before collecting data or calling Gemini.
- All business data reads use the caller's authenticated client and therefore remain subject to RLS; no service-role data client is used by this endpoint.
- The model receives aggregate operational/financial context rather than client names or contact details. Financial totals remain grouped by currency; net cash movement is explicitly distinguished from accounting profit; pipeline forecasts are labelled probability-weighted estimates.
- The assistant is instructed to propose only `create_task` and `notify_owner`, never claim execution, and return at most five proposals. The server independently normalizes/filters action types and bounds text fields.
- Proposed actions are persisted as pending and cannot be edited through authenticated table UPDATE. Review and execution are separate permission-checked RPCs; execution locks the action log and requires a recorded approval.

### ST3-017 — AI Assistant analytics silently aggregate capped query results
- **Severity:** Medium (decision-quality / reporting accuracy)
- **Location:** `supabase/functions/codex-ai-assistant/index.ts`, aggregate input queries and `context` construction.
- **Evidence:** the endpoint fetches fixed maximums (tasks 1,500; projects 750; sales opportunities 1,000; payments 2,000; expenses 2,000; subscriptions 1,000; targets 1,500), then calculates totals from the returned arrays. Unlike the Agent summary tools, the assistant context does not include returned-row counts or a `may_be_truncated` flag for each dataset.
- **Impact:** if a visible dataset exceeds its cap, totals, overdue counts, target completion and financial summaries may be understated while the model presents them as complete.
- **Disposition:** Stage 4 should use database-side aggregate RPCs/counts or bounded pagination, and attach explicit completeness/truncation metadata to every metric. The model must be instructed to qualify conclusions when source coverage is partial.

### Review boundary
- Source inspection only. No Gemini API request, AI action proposal, approval, task creation, or data export was performed.
- No Production data, AI secrets, Edge Functions, database schema, build, analyzer, or tests were changed/run.


## 12. Source/Production review pass 10 — AI Agent RPC boundary and Automation validation

### Positive controls verified
- The AI Agent runtime authenticates the bearer session with Supabase Auth and requires an active employee profile plus `ai.view`.
- Agent department scope is checked in the Edge Function before planning. Enabled tools are restricted to a code-owned registry; database rows cannot introduce executable code or SQL. Each enabled tool's permission key must match the registry definition, and the caller's permission is rechecked.
- Agent memory is loaded through the authenticated user client, separated into shared (`owner_uid IS NULL`) and per-user memory, limited to 20 records per scope and a 6,000-character serialized budget. Memory values are explicitly treated as untrusted context.
- Agent plans are schema-validated, bounded by per-agent tool-call limits, persisted with input digests, and require approval when the agent, tool definition, configured tool, or risk level requires it. The review RPC requires a finalized plan and locks the run/approval rows. The task-create RPC rechecks active account, `ai.view`, `tasks.manage`, run ownership/manager authority, current agent/tool enablement, finalized plan membership, and approval; task and tool-call success are committed atomically. A retry after committed task creation returns the stored result rather than creating a duplicate.
- Production RLS read policies were inspected for Agent, tool, run, approval, and memory tables. Run/approval/tool-call visibility is limited to the requester or `ai.manage`; memory visibility is limited to AI managers or the permitted shared/personal and department scope.
- Production automation triggers were inspected read-only. They fire only for the supported business events and call a SECURITY DEFINER trigger wrapper with a fixed search_path. Automation run history is SELECT-only for authenticated users with `automation.view`; rules are separately gated by `automation.view` / `automation.manage`.

### ST3-018 — Agent department scope is enforced in the Edge Function but omitted from the callable request RPC
- **Severity:** Low/Medium (authorization consistency and approval-queue integrity)
- **Location:** Production `public.request_codex_ai_agent_run(uuid,text)` and `supabase/functions/codex-ai-agent-runtime/index.ts`.
- **Evidence:** the Production RPC is executable by `authenticated` and checks active account, `ai.view`, enabled agent, and all enabled-tool permissions, but it does not enforce the agent/employee department boundary. The runtime's `loadAgentAndTools` performs that department check before it calls the RPC. The Production RLS INSERT policy on `codex_ai_agent_runs` permits an active `ai.view` user to create their own queued/awaiting-approval run; it does not add a department predicate.
- **Impact:** a caller can invoke the exposed RPC directly for an enabled agent outside their department and create a run/approval record even though the Edge Function would reject the same request before model planning. The direct RPC does not itself execute the model or tools, so this is not evidence of cross-department business-data disclosure or tool execution; it can nevertheless pollute run/approval history and create misleading work for AI managers.
- **Disposition:** Stage 4 should move the department-scope predicate into a shared private database helper and enforce it in the RPC (and retain the Edge Function check as defense in depth). Add a negative RLS/RPC contract test for cross-department requests and verify Owner/Admin exception behavior. Do not change Production during review.

### ST3-019 — Automation rule validator accepts more actions than the execution engine processes
- **Severity:** Medium (saved rules can fail at runtime)
- **Location:** Production `public.validate_codex_automation_rule()` and `public.process_codex_automation_event(text,jsonb,text)`.
- **Evidence:** the Production validation trigger accepts action arrays containing up to 10 entries. The event processor rejects arrays with more than 5 entries and records the automation run as failed. The current UI exposes only one action, but the authenticated rule-write path and database validator permit larger arrays.
- **Impact:** a rule with 6–10 actions can be accepted and saved successfully, then fail whenever its matching business event occurs. This is a validation/execution contract mismatch, not merely the UI's missing multi-action editor.
- **Disposition:** Stage 4 should align the database validator, runtime engine, UI limits, and regression tests to one explicit maximum (preferably five unless product requirements establish otherwise). No automation rules or business events were modified or executed during this review.

### Review boundary
- Read-only inspection of development-branch source and Production function/RLS/trigger definitions only.
- No Agent plan/run/approval/cancellation was created or executed; no Gemini request was sent.
- No automation rule/event, task, notification, customer, employee, or finance data was modified.
- No Production migration, Edge Function deployment, build, analyzer, or test was run.


## 13. Source review pass 11 — outbound HTTP targets, integrations, and infrastructure monitoring

### Positive controls verified
- `test-api-integration` requires an authenticated Supabase session and `integrations.manage`; it loads integration configuration server-side, retrieves credentials through the Vault-backed RPC, limits supported auth modes and HTTP methods, blocks URL credentials/query/hash/non-HTTPS/nonstandard ports, validates DNS A/AAAA results, limits redirects, and blocks cross-origin redirects so API credentials are not forwarded to a different origin.
- `check-infrastructure` requires either a valid cron secret or an authenticated caller with `infrastructure.manage`. It restricts checks to public HTTPS hostnames, validates each redirect, limits redirect count, applies request timeouts, caps scheduled batches, and records monitor history. Certificate Transparency results are explicitly labelled advisory rather than a direct certificate check.
- Integration secrets are not selected into the UI's normal integration list; the UI sends a new secret only to the Edge Function, and the function stores/retrieves it through Vault-backed RPCs.

### ST3-020 — Outbound URL validation is vulnerable to DNS-rebinding/TOCTOU risk
- **Severity:** High (potential server-side request forgery and credential exposure; exploit not demonstrated)
- **Location:** `supabase/functions/test-api-integration/index.ts` (`validatePublicUrl` / `requestHealth`) and `supabase/functions/check-infrastructure/index.ts` (`validatePublicHttps` / `checkTarget`).
- **Evidence:** both functions resolve A/AAAA records through DNS-over-HTTPS and reject answers classified as private, loopback, link-local, or otherwise disallowed. However, after validation they call `fetch()` with the original hostname rather than pinning the outbound connection to the exact validated address set. Redirects repeat the same validate-then-fetch pattern. DNS can therefore change between the validation lookup and the actual outbound connection (DNS rebinding / time-of-check-to-time-of-use).
- **Impact:** a configured hostname could pass the public-IP check and resolve differently at connection time. In the API integration path, the outbound request can carry a Vault-retrieved Bearer, Basic, or API-key header, creating a potential route for those credentials to be sent to an unintended internal destination. The infrastructure path also performs service-role-backed outbound requests. This is a source-level risk assessment; no rebinding domain, internal endpoint, or exploit request was created or tested.
- **Disposition:** Stage 4 must use a DNS-pinned outbound transport or a controlled egress proxy that binds resolution and connection to verified public addresses, revalidates every redirect, preserves correct TLS hostname verification, and blocks private/reserved address ranges at connection time. Add safe negative tests for private IPv4/IPv6, mixed public/private DNS answers, redirect rebinding, and DNS changes between lookup and connection. Do not weaken authentication or the current outbound restrictions. No Production function was changed or redeployed.

### Review boundary
- Source and Production definitions were inspected read-only. No integration secret was created, rotated, read into the chat, or sent to an endpoint.
- No infrastructure monitor was added or run; no outbound request was made to a user-configured target.
- No Production data, Edge Functions, migrations, secrets, deployments, builds, analyzer, or tests were changed/run.


## 14. Source/Production review pass 12 — Internal Chat, attachments, Notifications, and Audit Logs

### Positive controls verified
- Production RLS is enabled on `internal_messages`, `chat_contacts`, `chat_message_attachments`, `notifications`, and `audit_logs`.
- Direct messages are visible only to their sender or recipient. Team-wide messages are visible to the sender and users with `team.view`; sending team-wide announcements separately requires `messages.team_announce`.
- A database BEFORE UPDATE trigger makes message identity, sender, recipient, body, subject, team-wide flag, and creation timestamp immutable. Only the recipient can set a direct-message read receipt, and it can be set once; the database writes the authoritative timestamp.
- Chat attachments are stored in a private bucket with a 20 MiB bucket limit and explicit MIME allowlist. Storage insert/read/delete policies bind files to the sender/message and permit reads only to conversation members (or authorized team viewers for team-wide messages). Attachment rows are constrained to 20 MiB and a valid message foreign key.
- Notification rows are RLS-scoped to their recipient. Audit log rows are SELECT-only through the `audit.view` permission policy. The UI recursively redacts keys containing password/secret/token/authorization/API-key patterns before displaying before/after JSON.
- Knowledge Base revision snapshots are generated by a database trigger, and revision reads are RLS-scoped to article author, knowledge managers, or viewers of published team-visible articles.

### ST3-021 — Audit Log view silently truncates the accessible search window to 300 records
- **Severity:** Low (audit usability/completeness; underlying database records are not shown to be deleted)
- **Location:** `lib/features/audit/presentation/audit_logs_page.dart`.
- **Evidence:** `_load()` orders by newest first and applies `.limit(300)`. Search, entity filters, and action filters are then applied only to this in-memory subset. There is no pagination or server-side search in the page.
- **Impact:** users with `audit.view` cannot find older matching audit events from this page once they fall outside the newest 300 rows. The page's "results" count can be mistaken for the total available history.
- **Disposition:** Stage 4 should implement cursor/range pagination and server-side filters/search, show the loaded range and total/count semantics clearly, and add regression coverage. No audit rows were changed.

### ST3-022 — Chat history is capped at the latest 150 messages without a history-loading path
- **Severity:** Low (functional history gap; no unauthorized access identified)
- **Location:** `lib/features/chat/presentation/chat_page.dart`.
- **Evidence:** both direct and team-wide conversation queries order newest-first and apply `.limit(150)`; the page then sorts only those fetched rows for display. There is no older-message pagination or "load earlier" mechanism. Unread sender aggregation is separately capped at 5,000 rows.
- **Impact:** older conversation history is not discoverable in the UI after a conversation exceeds 150 messages, even though the database retains the rows.
- **Disposition:** Stage 4 should add stable cursor pagination (created_at plus id tie-breaker), preserve current conversation scope, and make unread-count truncation explicit or replace it with a grouped count query. No messages or read receipts were modified.

### Notification behavior checked
- Notification reads and updates are constrained to the current recipient by RLS. The page loads at most 200 newest notifications; this is a current display cap, with no older-notification pagination.
- Task-derived notices are synchronized only for users with task-view/manage permissions; other users receive their own stored notifications without task data synchronization.
- The notification tile currently routes to Tasks on tap. Existing task-overdue and due-soon categories align with that route.

### Review boundary
- Production inspection was read-only. No chat message, attachment, signed URL, notification, audit row, or knowledge article was created, changed, opened, or deleted.
- No build, analyzer, tests, Production migration, Edge Function deployment, or Vercel action was run.


## 15. Source/Production review pass 13 — User lifecycle and permission administration

### Positive controls verified
- Production `app_users` and permission catalog/assignment/override tables have RLS enabled. Direct table mutation policies are absent for the RBAC control tables; authenticated mutation flows use SECURITY DEFINER RPCs.
- Role changes, account activation/deactivation, department changes, individual permission overrides, and template management RPCs are restricted to an active Owner. `users.manage` is explicitly non-delegable.
- Role assignment RPC accepts only `admin` or `member`; it cannot create or assign Owner. Owner self-role/self-deactivation protections are present, and the last active Owner cannot be deactivated.
- Permission override and template RPCs lock target/template rows, reject Owner targets, validate permission keys, and write audit records. Template assignment checks target activity and department compatibility. The current role resolver checks active account status, individual override, matching active template, department defaults for Members, then role defaults.
- The disabled-account role resolver returns the explicit `disabled` key rather than NULL, so the Owner-only comparisons inspected here do not have a NULL-comparison bypass.

### ST3-023 — Changing a Member to Admin retains the old department and any department-scoped permission template
- **Severity:** Medium (role/permission consistency; possible unintended privilege carry-over)
- **Location:** Production `public.set_codex_user_role(text,text)`, `public.has_codex_permission(text)`, and `lib/features/users/presentation/users_page.dart`.
- **Evidence:** the role RPC updates only `app_users.role`; it does not clear `app_users.department` or reconcile `user_permission_template_assignments`. The UI role-change action calls only `setRole` and does not request or apply a department transition. New Admin creation explicitly requires `department = null`, and the UI disables department selection for Admin. The permission resolver continues applying an assigned active template when its department matches the user's stored department.
- **Impact:** promoting a Member who has a department-specific template to Admin leaves the former department value and template assignment in place. The template's permissions can continue contributing to the Admin's effective permissions even though Admin accounts are intended not to use employee department profiles. This can create an unexpected access set and inconsistent employee-directory display. No current user account was inspected or changed to demonstrate an affected instance.
- **Disposition:** Stage 4 should make role transition atomic and explicit: promotion to Admin clears department and either removes or safely revalidates department-scoped template assignments; demotion to Member requires a valid department and revalidates any template. Record before/after permission state in audit logs and add regression coverage for Member→Admin and Admin→Member transitions. Do not change Production during review.

### Review boundary
- Read-only inspection of RBAC table policies, role/permission RPC definitions, account triggers, and development-branch UI/repository source.
- No user role, department, activation state, override, template, or assignment was changed. No account was created or deactivated.
- No Production migration, deployment, build, analyzer, or test was run.


## 16. Source/Production review pass 14 — Reports and client Excel export

### Positive controls verified
- The Reports page only loads client/task/CRM metrics when the corresponding client-side permission policy allows those reads; actual data access remains subject to Supabase RLS.
- Owner weekly report UI is additionally gated to the Owner role and `viewOwnerWeeklyReports`. The report Storage bucket is private, and Production Storage policies restrict report objects to active Owner accounts.
- Production `log_client_export` validates supported export types, requires an active CODEX UID, and checks `clients.export_all` plus `clients.view_all` for all-client export; other export categories have their own permission checks.
- Client Excel import is handled through an atomic SECURITY DEFINER RPC requiring `clients.import`, with a 10,000-row cap, duplicate checks, per-row outcomes, transaction rollback on failure, and batch UUID idempotency.

### ST3-024 — Client Excel export implementation is currently unreachable and does not enforce export permission before file generation
- **Severity:** Medium (missing export workflow; potential data-governance gap if the helper is reconnected)
- **Location:** `lib/features/clients/presentation/clients_page.dart` (`_exportClients`) and Production `public.log_client_export`.
- **Evidence:** the private `_exportClients(List<Client>)` method has no call site in the ClientsPage source and no export control is rendered in that page. Within the method, the workbook is generated before any permission check. The method chooses the audit export type based only on `viewAllClients`; it does not check `clients.export_all` before creating/sharing the file. An audit RPC failure is caught and deliberately does not block the share operation. The Production audit RPC correctly rejects all-client export unless both `clients.export_all` and `clients.view_all` are present.
- **Impact:** as currently written, the ClientsPage exposes no reachable Excel export action. If the helper is reconnected without adding a permission gate, a user who can view clients but lacks export permission could still generate/share a workbook; the audit failure would only produce a warning and would not prevent the export.
- **Disposition:** Stage 4 should either remove the dead helper if export is out of scope, or add an explicit export-permission check before workbook generation and sharing, align export type selection with both view and export permissions, and decide whether audit failure should block sensitive exports. Add tests for assigned-only export, all-client export, and view-without-export permission. No client workbook was generated or shared during review.

### Review boundary
- Source and Production policy/function definitions were inspected read-only. No client records were exported, imported, modified, or shared. No weekly report was generated or downloaded.
- No Production migration, Edge Function deployment, build, analyzer, test, or Vercel action was run.


## 17. Source review pass 15 — System diagnostics and server logging

### Controls verified
- The Owner-only System Logs page accurately labels its scope: an in-memory current-session diagnostic buffer, capped at 500 entries, not persistent server logs or historical telemetry.
- Client diagnostics redact common bearer/JWT, password, token, secret, API-key, authorization, OAuth verifier, and credential-bearing URL patterns before retaining details in the session buffer. Stack traces are printed only in debug mode.
- The shared Edge Function logger emits structured, bounded messages and redacts common credentials and OAuth query parameters. The reviewed call sites pass error objects rather than request bodies or raw authorization headers.
- The Social OAuth callback's catch path logs only a static/controlled error message; provider token exchange errors are converted to a generic static exception. The weekly report generator's logged Supabase/storage errors are operational errors, not request bodies or credential values.
- The UI clearly distinguishes client session diagnostics from server-side Supabase function logs. No claim is made that this page is a complete monitoring or alerting system.

### Residual operational note (not a new defect)
- Server logs remain in Supabase's function-log facility; the in-app System Logs page does not aggregate them. This is documented in the UI and should remain explicit in release documentation until a separately authorized server-log integration exists.

### Review boundary
- Read-only inspection of client logger, Owner-only logs UI, shared Edge logger, and relevant Edge Function catch paths.
- No log entries were cleared, no server log query was executed, and no secrets/request bodies/headers were retrieved.
- No Production setting, data, migration, deployment, build, analyzer, or test was changed/run.


## 18. Source/Production review pass 16 — Router guards, workspace search, and calendar scope

### Controls verified
- The router re-reads the current permission policy on navigation refresh and redirects unauthorized routes before building their page.
- `AccessPolicy.allowsLocation` explicitly handles nested client edit/new routes, team/user pages, reports, attendance, invoices, social, integrations, AI, infrastructure, and other registered modules.
- Workspace search filters its static route index through `allowsLocation`; the collapsed desktop sidebar applies the same permission filter. Individual expanded sidebar items also independently check route access.
- The current Production role and department defaults explicitly allow `home.view` for Owner, Admin, Member, and all configured departments.

### ST3-025 — Router can loop when an account is explicitly denied home.view
- **Severity:** Medium (navigation lockout for a valid permission configuration)
- **Location:** `lib/core/router/app_router.dart` redirect and `lib/core/security/access_policy.dart`.
- **Evidence:** for any signed-in route denied by policy, the router redirects to `/home`. The same guard then checks `/home`; if `home.view` is false, it redirects to `/home` again. Production `set_codex_user_permission` allows an Owner to set any known permission key (except non-delegable `users.manage`) to false for an active non-Owner, and `home.view` is a known permission. Current role and department defaults are true, so this is a conditional configuration edge case, not evidence that a current user is affected.
- **Impact:** a Member/Admin whose `home.view` is explicitly disabled can enter a repeated redirect cycle rather than receiving an Access Denied page or a safe permitted destination.
- **Disposition:** Stage 4 should add a dedicated access-denied route that does not require `home.view`, and make redirect logic avoid redirecting a route to itself when the fallback is also denied. Add a router test for a user with `home.view=false`. No permission was changed during review.

### ST3-026 — Workspace search is page navigation only, not global business-data search
- **Severity:** Medium (product capability gap)
- **Location:** `lib/app/app_shell.dart` (`_workspaceSearchItems`, `_openWorkspaceSearch`).
- **Evidence:** the search index is a static list of 25 page labels and English keywords. Matching is performed locally against those strings; selecting a result navigates to a route. It does not search clients, tasks, projects, invoices, conversations, content, or other business records. The UI labels it "بحث في الصفحات", which accurately describes the current limited behavior.
- **Impact:** the planned Global Search / Search Results capability is not implemented; users cannot locate business records from the workspace search.
- **Disposition:** Stage 4 should either implement permission-scoped, server-side search across approved entity types with pagination and RLS-safe results, or keep this control explicitly named "Page search" and track global record search as a separately scoped feature. Never query privileged tables with service-role access for ordinary user search.

### ST3-027 — Unified Calendar is absent from the current route and feature tree
- **Severity:** Medium (approved-scope completion gap)
- **Location:** `lib/core/router/app_router.dart`, `lib/app/app_shell.dart`, repository `lib/features` tree.
- **Evidence:** the route table has no `/calendar` or equivalent unified-calendar route; the feature tree has no calendar module. Current date-related experiences are limited to attendance shifts, task due dates, and CRM follow-ups within their respective pages.
- **Impact:** the agreed Unified Calendar experience combining relevant work dates/events is not available as a standalone navigable feature.
- **Disposition:** Stage 4 should define event sources, visibility permissions, time-zone handling (Cairo business date where attendance is involved), recurrence/updates, and deep links before implementing a unified calendar. Do not silently infer that attendance shifts alone satisfy this requirement.

### Review boundary
- Read-only inspection of development router, navigation/search source, AccessPolicy, and Production permission RPC/default rows.
- No user permissions, calendar events, business records, routes, migrations, or Production data were changed.
- No build, analyzer, test, deployment, or Vercel action was run.


## 19. Source/Production review pass 17 — Task dependency enforcement and project access

### Positive controls verified
- Production RLS is enabled for `tasks`, `task_dependencies`, and `projects`.
- Task reads are scoped to the assigned employee/creator or users with `tasks.manage_team`; task updates require `tasks.manage` and either team-management scope or assignment to the current user.
- Task dependency rows are separately scoped; insertion requires active account, task view/manage permissions, creator identity, and appropriate ownership/team scope.
- A database trigger validates that dependencies remain within one project and rejects cycles. Project reads are limited to users with project-management permission or the project's owner/member scope; project mutations require `projects.manage`.
- The task UI/repository performs a detailed dependency check for finish-to-start, start-to-start, finish-to-finish, and start-to-finish rules before changing a task to In Progress or Done.

### ST3-028 — Task dependency completion rules are enforced only in the client, not at the database boundary
- **Severity:** Medium (workflow integrity bypass)
- **Location:** `lib/features/tasks/data/tasks_repository.dart`, Production `public.tasks` update policy and `guard_task_update_fields()` trigger.
- **Evidence:** `saveTask()` calls the client-side `_validateTaskDependencies()` before saving In Progress/Done states. Production RLS permits an otherwise authorized task manager to update an assigned task, and the database `guard_task_update_fields()` trigger enforces employee reassignment/client restrictions and timestamps but does not validate whether predecessor dependencies are satisfied. The dependency trigger validates graph integrity (same project/no cycles) only; it does not guard task status transitions.
- **Impact:** a caller with legitimate task-update access can bypass the Flutter repository and update the task status directly through the Supabase API, marking it In Progress or Done even when its dependencies are unsatisfied. This is not an RLS data-disclosure issue; it is a server-side business-rule enforcement gap.
- **Disposition:** Stage 4 should move dependency transition validation into a database trigger or atomic status-transition RPC that locks the relevant task/dependency rows and evaluates all four dependency types and lag rules using server time. Keep the client validation for immediate feedback, but treat it as UX only. Add negative tests for each unsatisfied dependency type and positive tests for satisfied dependencies. Do not alter Production during review.

### Review boundary
- Read-only inspection of task repository, project UI, Production RLS, task/project triggers, and dependency validation function.
- No task status, dependency, project, or employee record was modified. No task automation was triggered.
- No Production migration, build, analyzer, test, deployment, or Vercel action was run.


## 20. Source/Production review pass 18 — CRM, sales pipeline, contracts, and invoice handoff

### Positive controls verified
- Production RLS is enabled on clients, CRM activities, sales activities, opportunities, quotations, contracts, invoices, invoice items, and payments.
- Client reads are permission- and assignment-scoped. CRM activity reads/writes require active account and CRM permissions, with client scope checks.
- Sales activity rows are scoped through their parent opportunity and the current user/team-management permissions.
- Quotation creation is an atomic RPC: it validates client/opportunity relationship, requires at least one valid line item, validates non-negative discount/tax, calculates totals server-side, and writes quotation + items in one transaction.
- Quote-to-invoice conversion locks the quotation row, requires an accepted quotation, rejects an existing non-cancelled invoice, requires line items, and creates invoice + copied line items atomically.
- Production has a unique constraint on `client_contracts.contract_number`; this closes the race around the UI's pre-insert duplicate check for contract creation from a quote.
- Contract-to-project conversion is atomic, locks the contract, requires active status and no existing project link, and creates/links the project in one transaction.

### ST3-029 — Sales opportunity assignment does not reject inactive employee accounts
- **Severity:** Medium (ownership and workflow integrity)
- **Location:** Production `public.update_codex_sales_opportunity(text)` implementation and `sales_opportunities.owner_uid`.
- **Evidence:** the RPC requires an authenticated active caller with `sales.manage`, locks the target opportunity, then writes `owner_uid = COALESCE(p_owner_uid, owner_uid)`. The `owner_uid` foreign key only verifies that the UID exists in `app_users`; it does not require `app_users.is_active = true`. The RPC body does not query or validate the target account's active status.
- **Impact:** a manager can assign a live opportunity to an existing but deactivated account. The row remains valid at the FK level, but the inactive employee cannot perform follow-ups, and sales-view users may no longer have an active owner to work from.
- **Disposition:** Stage 4 should validate the target `app_users` row is active (and, if applicable, eligible for the Sales department) inside the same transaction before changing the owner. Consider an explicit unassigned workflow rather than silently accepting inactive UIDs. No assignment was changed during review.

### ST3-030 — CRM timeline combines two activity sources but deliberately restricts actions on Sales-origin records
- **Severity:** Informational / no defect
- **Evidence:** the CRM timeline merges `client_activities` and `sales_activities`, marks Sales-origin records, and disables CRM completion/deletion controls for those rows. Sales follow-up completion is handled in the Sales activity page. The separate repository writes/deletes only `client_activities`; current UI does not route Sales-origin records into those mutations.
- **Disposition:** no fix required based on reviewed call paths. Preserve the source distinction if the CRM UI is expanded later.

### Review boundary
- Read-only inspection of development CRM/Sales/Contracts/Invoices source and Production RLS, RPC definitions, foreign keys, and unique constraints.
- No CRM activity, opportunity, quotation, contract, invoice, payment, or customer record was modified.
- No Production migration, build, analyzer, test, deployment, or Vercel action was run.


## 21. Source/Production review pass 19 — Invoice lifecycle and financial-field integrity

### Positive controls verified
- Production invoice RLS requires an active account with `finance.view` for reads and `finance.manage` for writes; inserts also bind `created_by_uid` to the authenticated UID.
- `record_client_invoice_payment` locks the invoice row, accepts only sent/partially-paid/overdue invoices, rejects non-positive or >2-decimal payments and overpayments, inserts the payment, and updates paid amount/status in one transaction.
- The invoice status trigger blocks direct paid-amount edits outside payment/reversal RPC context, blocks cancelling invoices with received payments, blocks invalid status transitions, and prevents reopening a cancelled invoice.
- Invoice deletion is blocked when any payment record exists. Reversal approval locks the relevant payment/invoice and updates the invoice and reversal record together.
- The invoice UI only exposes draft-to-sent and eligible unpaid cancellation actions; payment capture uses the dedicated RPC.

### ST3-031 — Issued invoice commercial fields remain directly mutable by finance managers
- **Severity:** Medium (financial record integrity / auditability)
- **Location:** Production `client_invoices_update` RLS policy and `public.guard_client_invoice_status_transition()`.
- **Evidence:** the update policy permits an active user with `finance.manage` to update an invoice row. The BEFORE UPDATE trigger protects `paid_amount` and validates `status` transitions, but it does not prevent changes to other commercial fields such as `client_id`, `invoice_number`, `currency`, `subtotal`, `discount_amount`, `tax_amount`, `total_amount`, `issue_date`, `due_date`, `quotation_id`, or `contract_id` after the invoice leaves draft. No separate immutable-issued-invoice trigger was found on `client_invoices`.
- **Impact:** an authorized finance manager using the direct Supabase API (rather than the current UI) can alter the commercial basis or client linkage of an already-issued invoice without going through a controlled amendment/reissue workflow. The audit trigger records row changes, but does not itself enforce commercial immutability.
- **Disposition:** Stage 4 should enforce server-side immutability of issued invoice commercial fields. Define a controlled amendment/reissue or cancellation-and-replacement process, preserving payment/reversal rules and audit history. Keep only explicitly permitted operational fields editable after issue. Do not modify Production during review.

### Review boundary
- Read-only inspection of invoice UI, Production invoice RLS, status/payment triggers, and payment/reversal RPCs.
- No invoice, payment, reversal, customer, or financial record was modified.
- No Production migration, build, analyzer, test, deployment, or Vercel action was run.


## 22. Source/Production review pass 20 — Finance report export authorization

### ST3-032 — Finance export button and server audit RPC use different permissions
- **Severity:** Medium (permission mismatch / broken export workflow)
- **Location:** `lib/features/erp/presentation/finance_panels.dart` (`canExport`, `_exportFinanceReports`) and Production `public.log_client_export(text,integer,jsonb)`.
- **Evidence:** the finance panel displays the export action when the client-side policy has either `finance.view` or `finance.manage`. After generating the workbook, it calls `log_client_export` with `p_export_type='report'`. Production RPC requires `reports.view` for this export type. The UI does not check `reports.view` before enabling the action. The RPC call occurs before the file-share call and any RPC error is caught by the outer handler, so a finance-authorized user without `reports.view` receives an export failure and the workbook is not shared.
- **Impact:** the interface advertises an action that the server rejects for some valid permission combinations. It also couples financial export availability to the generic Reports permission rather than a clearly defined finance-export permission.
- **Disposition:** Stage 4 should align both sides: either require `reports.view` in the UI and explain the requirement, or introduce a dedicated permission for finance report export and enforce it consistently in the RPC. Preserve row-level RLS on all exported tables. No export was performed during review.

### Review boundary
- Read-only inspection of the finance export handler and Production `log_client_export` function.
- No financial rows were exported or changed; no permission was changed.
- No Production migration, build, analyzer, test, deployment, or Vercel action was run.


### Review pass 21 — Subscriptions lifecycle and Production scheduler

- Reviewed the subscription UI, client_subscriptions schema/constraints/RLS/triggers, and the active Production cron.job schedule.
- Confirmed the UI supports manual create/edit/pause/resume/cancel and stores billing interval plus next_billing_date. The table also has end_date, but the current dialog does not expose or write it.
- Confirmed the table has only an audit trigger; the active Production cron inventory contains weekly owner reporting, infrastructure checks, overdue-invoice processing, and social sync, but no subscription renewal/expiry/reminder job.
- Recorded ST3-033 (Medium — subscription lifecycle capability gap): subscriptions whose next_billing_date passes remain active until a user manually changes status; there is no automatic renewal invoice/payment creation or reminder workflow. This is a confirmed gap against a full recurring-subscription lifecycle, not evidence of unauthorized access. Stage 4 should either implement a safe, idempotent renewal/reminder lifecycle or explicitly scope the module as manual tracking only.
- Confirmed subscription RLS uses private.has_codex_permission, whose current-UID resolver returns NULL for inactive accounts; inactive accounts therefore do not pass the permission function. No bypass was identified in this pass.
- Review was read-only. No subscription records, cron jobs, schema, migrations, Production functions, or settings were modified. No builds, analyzer, tests, or deployments were run.
- Rechecked current Supabase Advisors and recent operational logs; current counts and limitations are summarized in the Stage 3 status note. Advisor warnings are not automatically treated as exploitable vulnerabilities; each requires context and review.


### Review pass 22 — Infrastructure monitor reliability and current Advisor snapshot

- Queried the last 24 hours of Supabase operational logs and the corresponding Production infrastructure monitor/check records.
- Observed 16 HTTP 503 responses for scheduled invocations of /functions/v1/check-infrastructure within 3,078 total log events. These invocations did not create non-up infrastructure check rows; the 168 recorded checks in the same 24-hour window were all up.
- At the latest read-only inspection, the single active monitor (CODEX SYSTEM Production Web) was up, with HTTP 200 and a 64 ms response. This does not establish the root cause of the earlier 503 responses; they appear to be intermittent function-invocation failures rather than confirmed target downtime.
- Recorded **ST3-034 (Medium — operational reliability observation):** scheduled infrastructure monitoring has intermittent 503 invocation failures, creating missed monitoring intervals. Stage 4 should inspect platform/function invocation diagnostics and add bounded retry/alerting or an independent health signal; do not mislabel these events as website downtime without monitor evidence.
- Current Supabase Advisor snapshot: 26 authenticated-callable SECURITY DEFINER warnings (previously reviewed individually; not automatically vulnerabilities), one INFO for the intentionally policy-less private login-rate-limit table, leaked-password protection warning, 20 unindexed foreign keys, 119 unused-index notices, and 3 multiple-permissive Attendance SELECT-policy warnings. Health Advisor returned no findings.
- The 3 Attendance policy warnings remain a performance/maintainability concern, not evidence of a row-level security bypass based on the prior policy review. Unused-index notices are not deletion instructions; index usage needs workload/retention context.
- Review was read-only. No monitors, schedules, secrets, functions, data, schema, or settings were changed. No builds, analyzer, tests, or deployments were run.


## Stage 4 remediation pass 1 — Production fixes and verification (2026-12-21)

### Applied Production migrations
- `20261221174514_codex_stage4_integrity_scope_guards`: user-role/template cleanup, AI department scope, automation action cap, task dependency guard, issued-invoice immutability, and active sales-owner validation.
- `20261221175908_codex_infrastructure_monitor_retry`: run monitor scheduler every minute with a 45-second request timeout; per-monitor interval filtering prevents extra checks and enables retry after transient failures.
- `20261221180554_codex_attendance_policy_index_cleanup`: split three Attendance manage-ALL policies into INSERT/UPDATE/DELETE while retaining scoped SELECT policies; add indexes for all 20 Advisor-reported unindexed foreign-key columns.
- All three migrations are applied in Production and recorded in Supabase migration history.

### Verified regression checks
- All temporary fixtures were run inside transactions followed by ROLLBACK; no test users or business records remain.
- Verified Owner role promotion clears stale department and template assignment.
- Verified direct AI RPC rejects a Marketing Agent for a Sales Member.
- Verified task dependency guard blocks a dependent task until its predecessor completes, then permits the transition.
- Verified issued invoice commercial fields are immutable, inactive sales owners are rejected, and automation rules with more than five actions are rejected.
- Verified disabled accounts resolve to `disabled`, are inactive, and cannot access `home.view` or `finance.manage`.
- Owner/Admin/Member permission matrix and scoped RLS checks passed with temporary fixtures; no persistent test account was created.

### Source and Edge Function remediations
- ST3-007 payment/reversal inputs reject more than two decimal places.
- ST3-009/ST3-010 inactive social accounts are excluded from sync and rejected by OAuth callback.
- ST3-013 Meta sync follows up to three pages per run and reports when more history remains.
- ST3-020 integration and infrastructure requests connect to the exact validated public IP while preserving TLS hostname/certificate validation; redirects are revalidated. The pinned HTTPS Deno network test passed.
- Production Edge Functions deployed: `social-sync`, `social-sync-scheduler`, `social-oauth-callback`, `test-api-integration`, `check-infrastructure`.
- ST3-034 retry schedule produced consecutive HTTP 200 invocations and the Production Web monitor stayed UP; continue 24-hour observation because earlier 503 root cause is not conclusively known.

### UI remediations
- ST3-024 client export has a visible permission-gated action and fail-closed audit logging.
- ST3-025 denied routes use a dedicated access-denied page, preventing a home redirect loop.
- ST3-031/ST3-032 issued invoices are protected server-side and finance export permission matches the reports permission.
- ST3-033 subscriptions are explicitly manual tracking (no automatic charge/invoice); end date is now exposed in the editor.
- ST3-035 (new): tests exposed duplicate GlobalKey crashes during route transitions. Replaced AnimatedSwitcher with a keyed TweenAnimationBuilder transition; navigation tests pass.
- Responsive widget tests cover 390px phone, 800px tablet, and 1440px desktop.

### CI/build
- Flutter Analyzer PASS; Flutter unit/widget tests PASS.
- Flutter Web release build PASS; Windows Desktop release build PASS.
- Deno type-check for all 12 Supabase Edge Functions PASS; pinned HTTPS network test PASS.
- Android APK build is retrying after a transient Android NDK archive download error on the first attempt.
- Vercel Preview/Production deployment is pending final Android result and preview verification.

### Remaining risks and follow-up scope
- Performance Advisor now reports zero unindexed foreign keys and zero multiple-permissive Attendance SELECT-policy warnings. Unused-index notices remain, including new indexes not yet exercised; do not delete based only on that notice.
- Security Advisor still reports reviewed authenticated SECURITY DEFINER warnings and the Free-plan leaked-password-protection warning. No blanket revokes were applied.
- Backup/restore proof remains absent because the user chose to stay on Free without creating backups; this is an accepted but material launch risk.
- Provider-side scheduled publishing, live OAuth/provider round-trip validation, social sync timing optimization, audit/chat pagination, unified calendar scope, and physical Android-device smoke test remain outstanding.


## Development branch verification update — 2026-12-21 (follow-up)

- Current development branch head at review start: `c5a0e76f30351b9376279fa7fcebf0670ecd7833`.
- GitHub Actions run `50864765851` passed Flutter verification (Analyzer and 65 tests).
- GitHub Actions run `50864765885` passed Flutter Web and Windows release builds; downloadable artifacts were produced for both platforms.
- GitHub Actions run `50864765996` passed the Android debug APK build and uploaded artifact `CODEX-System-Android-Test-APK`. A separate run `50866067036` was cancelled during Flutter setup before dependency installation; this does not invalidate the earlier successful APK artifact.
- Edge Function type-check passed on the reviewed source revision.
- Supabase Production migration ledger was subsequently rechecked at 176 entries; all 70 migration files in the then-current branch were represented in the ledger. The earlier 173-entry snapshot above is historical and must not be treated as current.
- Production Edge Function deployments later added `codex-ai-agent-runtime` and advanced `generate-owner-weekly-pdf` to version 6. Deployment status was verified; end-to-end execution against a real Owner session/report remains outstanding.
- Source review of `lib/core/router/app_router.dart` confirms denied routes now redirect to `/access-denied`, and the guard explicitly exempts that route, so the previously recorded ST3-025 redirect loop is closed in the reviewed source. This is source-level verification, not a runtime navigation test.
- The Android workflow currently builds a **debug APK** with Production Supabase endpoint/configuration. It is suitable only for controlled internal validation, not public distribution. A signed release APK requires a separately approved signing configuration.
- Development-branch CI triggers are being enabled in this commit so subsequent development pushes run verification and platform builds without using `main`.
- No Production migration, Edge Function deployment, Vercel Production deployment, or merge to `main` is part of this update.


## Stage 3 remediation follow-up — Automation queue (2026-12-22)

- **ST3-015:** source remediation authored in `supabase/migrations/20261222150000_move_automation_to_durable_queue.sql`. Business triggers now enqueue immutable event/action snapshots; a private `pg_cron` worker claims with `SKIP LOCKED`, executes in a separate transaction, and retries bounded failures. Source-only; Production migration has not been applied.
- **ST3-019:** the development migration chain already contains the Stage 4 validator correction limiting rules to five actions. The new worker enforces the same five-action runtime limit. No Production change was made in this pass.
- **ST3-016:** remains open. The automation rule editor still exposes one action and no condition builder; this is a product-capability follow-up, not a prerequisite for the queue's server-side safety.
- **Regression artifact:** `supabase/tests/automation_queue_regression.sql` added; not executed.
- **UI:** queued/running/succeeded/failed/skipped/awaiting-approval states now have Arabic labels. No runtime verification was performed.


## Stage 3 remediation follow-up — Automation rule editor (2026-12-22)

- **ST3-016:** UI limitation addressed in source. The Flutter dialog now supports one to five ordered actions, all three server-supported action types, and up to ten exact-match conditions with string/number/boolean values. New rules remain inactive on save.
- **Validation alignment:** the UI and worker use the five-action ceiling enforced by the latest database validator. The SQL regression artifact now checks the validator ceiling and that the enqueue trigger evaluates conditions.
- **Scope boundaries:** conditions use exact JSON equality with AND semantics. No arbitrary operators, external integrations, or automatic activation were introduced.
- **Validation status:** no Flutter analyzer, build, widget tests, SQL tests, or live DB checks were run.


## Stage 3 remediation follow-up — AI analytics coverage (2026-12-22)

- **ST3-017:** the dashboard's fixed per-table single-page limits have been replaced with stable ID-ordered pagination in 500-row pages, up to 5,000 visible rows per dataset. It probes one additional row to distinguish a complete dataset from a dataset that exceeds the cap.
- **Completeness disclosure:** the dashboard displays a visible partial-data warning naming every capped dataset. The Edge Function uses the same bounded pagination for tasks, projects, sales opportunities, payments, expenses, subscriptions, and employee targets; coverage metadata is included in model context and a deterministic server-side warning is appended to the assistant response whenever any dataset exceeds the cap.
- **Safety boundary:** all reads remain on the signed-in user's Supabase client and therefore retain existing RLS visibility. No service-role aggregation or cross-user data access was introduced.
- **Residual limitation:** datasets larger than 5,000 visible rows remain partial; the response explicitly identifies that limitation. A future database-side aggregate RPC can remove this cap without transferring full records to the client.
- **Validation status:** source review only. No Deno tests, Flutter analyzer/build, runtime query, or Production Edge Function deployment was performed.


## Stage 3 remediation follow-up — Audit log pagination (2026-12-22)

- **ST3-021:** the audit page no longer reads only the newest 300 rows and then filters locally. It now fetches 100-row pages with a stable `created_at DESC, id DESC` ordering and a one-row lookahead; users can load older records incrementally.
- Action/entity filters and search are applied to the Supabase query before pagination. Search covers actor UID, entity type, action, and exact UUID entity IDs; reserved filter characters are removed/quoted before building the PostgREST OR expression.
- The page labels the number of loaded rows rather than implying it is the total audit history. RLS remains enforced by the signed-in client.
- **Validation status:** source review only. No Flutter analyzer/build, database query, audit data mutation, or Production change was performed.


## Stage 3 source verification follow-up — Agent department authorization (2026-12-22)

- **ST3-018:** the latest development migration `20261221174514_codex_stage4_integrity_scope_guards.sql` replaces `public.request_codex_ai_agent_run` and enforces the department boundary inside the callable database RPC, including the Owner/Admin exception and Media/Social normalization. The Edge Function's department check remains defense in depth.
- This closes the reviewed source-level authorization mismatch on the development branch. Production has not been modified or re-verified in this pass, and no cross-department RPC test was executed.


## Stage 3 remediation follow-up — Chat history and unread counts (2026-12-22)

- **ST3-022:** direct and team conversations now fetch 150-message pages with deterministic `created_at DESC, id DESC` ordering and a one-row lookahead. A "load older messages" control retrieves the next page; attachment metadata is fetched for each newly loaded page.
- Realtime refreshes merge the newest page into already loaded history instead of discarding older messages. Switching recipient or team/direct mode clears the prior conversation's message and attachment state to prevent cross-conversation carryover.
- Unread sender aggregation remains capped at 5,000 rows, but the UI now explicitly warns when that cap is reached instead of presenting the count as necessarily complete.
- **Validation status:** source review only. No Flutter analyzer/build, realtime session, chat query, message/read-receipt mutation, or Production change was performed.

- **Realtime pagination refinement:** the chat page tracks the server-side page offset separately from the number of locally merged messages and advances it for newly arrived realtime inserts, preventing a new message at the top from shifting the next older-page range and silently skipping an older message.


## Stage 3 remediation follow-up — Notifications history and recipient scoping (2026-12-22)

- **ST3-027:** notification history no longer stops at a fixed 200-row query. The repository now loads stable 100-row pages ordered by `created_at DESC, id DESC`, and the UI exposes an explicit “load older notifications” control.
- Notification reads now explicitly constrain `recipient_uid` to the authenticated Supabase user. Single-row read updates and “mark all read” updates use the same recipient scope; “mark all read” updates every unread notification for that recipient, not only IDs present on the currently loaded page.
- Task-notice retirement/upsert remains recipient-scoped and continues to use the existing task visibility/RLS path.
- **Validation status:** source review only. No Flutter analyzer/build/test, live notification query, or Production mutation was performed.


## Stage 3 remediation follow-up — Workspace search coverage and async lifecycle (2026-12-22)

- **ST3-026:** record search now includes sales opportunities, sales quotations (by quote number), client contracts (by title or contract number), and client invoices (by invoice number), in addition to clients, tasks, and projects.
- Each added dataset is queried only when the signed-in user's loaded access policy grants its corresponding module permission: Sales, Contracts, or Finance. The signed-in Supabase client and existing RLS remain in use. Result taps route to the corresponding module; entity IDs are not used to bypass module-level access checks.
- Search requests now ignore late responses after the search dialog closes, preventing an asynchronous result from attempting to update a disposed dialog. Existing stale-query protection remains in place.
- **Still partial:** results remain bounded (5 per field query for clients/tasks/projects; 10 per added record query), there is no load-more pagination, and CRM activity history/other modules are not indexed. Search should not be described as exhaustive.
- **Validation status:** source review only. No Flutter analyzer/build/widget test, live database query, or Production change was performed.

- Search failures are now shown distinctly from a valid empty result, so temporary query/RLS/network errors are not presented as “no matching records.”



## Stage 3 follow-up — Scheduled social publishing is not provider-dispatched (2026-12-22)

### ST3-036 — Scheduled social posts are stored as planned state but are not automatically published by the provider

- **Severity:** High for the advertised scheduled-publishing capability; not evidence of an unauthorized publish or credential leak.
- **Evidence:** the social content schema stores `social_posts.status='scheduled'` and `scheduled_at`. The guarded `transition_codex_social_post` RPC validates `social.schedule` and a future timestamp, then only updates the database row. Its `published` transition similarly records `published_at` and an optional `post_url` after checking `social.publish`; it does not call a platform API or verify a provider publication result.
- The existing `social-sync-scheduler` cron invokes `social-sync` for connected active accounts. The inspected scheduler and sync handler implement account/content/metrics synchronization; they do not claim or dispatch due `social_posts` for publication.
- **Impact:** a post can appear as scheduled in CODEX without any mechanism in the reviewed source to publish it to Facebook, Instagram, or TikTok at its scheduled time. A manual status transition can also label a post published without provider confirmation. This is a functional gap and creates a risk of misleading status if the UI treats the database state as proof of external publication.
- **Disposition:** keep this capability explicitly labelled as planning/manual tracking until a provider-specific publishing workflow is designed. A complete implementation needs a durable due-post queue, atomic claim/idempotency, per-provider eligibility and permission checks, media/format validation, token refresh and revocation handling, provider response verification, bounded retries/dead-letter state, and reconciliation before setting `published`. Do not reuse the six-hour sync cron as a publishing worker. Do not make provider calls, alter social connections/tokens, or deploy a publishing function without a separately reviewed implementation and explicit approval.
- **Review boundary:** development-branch source and migration review only. No social post was claimed, published, edited, or deleted; no OAuth connection or token was read, refreshed, rotated, or changed; no provider API request, Production mutation, build, analyzer, test, or deployment was performed.


## Stage 3 follow-up — Attendance assignment lifecycle integrity (2026-12-22)

### ST3-037 — Schedule generation/assignment closure concurrency and cross-assignment attendance scope

- **Severity:** Medium; data integrity and operational correctness.
- **Evidence:** the earlier `generate_attendance_schedule_days` read an assignment without locking it, while `close_attendance_shift_assignment` locked and shortened that same row. Concurrent calls could therefore validate against a stale assignment period. Generation also silently ignored all employee/date conflicts via `ON CONFLICT DO NOTHING`, including a snapshot tied to a different assignment. Separately, closure checked for any later attendance row for the employee, even if that date belonged to a subsequent non-overlapping assignment.
- **Fix authored on development branch:** migration `20261222180000_harden_attendance_schedule_assignment_locking.sql` replaces both RPCs. Generation now locks the assignment row `FOR UPDATE`, locks the active shift `FOR SHARE`, validates its date window after obtaining the lock, and rejects a pre-existing schedule snapshot for the same employee/date that belongs to another assignment. Closure retains the same assignment-row lock and scopes attendance blocking checks to the assignment's own effective period.
- **Regression coverage authored:** `supabase/tests/attendance_assignment_locking_regression.sql` checks the function definitions for these guards. This is a static catalog assertion, not a concurrency integration test.
- **Residual verification:** migration and SQL assertions have not been executed; no live database, test database, production data, attendance rows, or employee accounts were accessed or changed. Actual concurrent transaction behavior remains unverified. No Flutter build/analyzer/tests or deployment was run.


### ST3-038 — Assignment creation and first schedule generation were separate transactions

- **Severity:** Medium; partial operational state.
- **Evidence:** the attendance UI previously inserted a row into `attendance_shift_assignments`, then made a separate RPC call to generate schedule days. If generation failed (for example, because the shift was deactivated or the date range was invalid), the assignment remained persisted with no initial schedule snapshots. Retrying could then fail on the assignment-overlap guard.
- **Fix authored on development branch:** migration `20261222181000_create_attendance_assignment_atomically.sql` adds `public.create_attendance_shift_assignment`. It checks the active CODEX account and `attendance.manage`, verifies the employee is active, inserts the assignment, and calls the guarded schedule-generation RPC in the same database transaction. Any generation failure rolls back the assignment insert.
- The attendance UI now calls this single RPC instead of two independent network operations.
- **Regression coverage authored:** `supabase/tests/attendance_assignment_atomicity_regression.sql` checks that the RPC includes assignment creation, schedule generation, permission enforcement, and active-employee validation.
- **Residual verification:** no SQL migration/test execution, database transaction test, Flutter analyzer/build, or UI test was performed. Atomic rollback behavior is supported by PostgreSQL function transaction semantics but remains unverified against the deployed schema. No Production changes or attendance records were made.

## Stage 3 follow-up — Final source and Production reconciliation findings (2026-12-23)

### ST3-039 — Audit log search parser was syntactically truncated

- **Severity:** High; Flutter compilation blocker.
- **Evidence:** the UUID `RegExp` condition ended mid-expression, leaving the method and class structure malformed; the remainder of the intended search filter was displaced after the class closure.
- **Fix authored:** restored the complete UUID validation, entity-ID filter append, query OR expression, and method/class boundaries. The UUID branch is restricted to canonical 36-character hexadecimal/hyphen identifiers.
- **Residual verification:** source inspection only; analyzer/build are deferred to the final verification stage.

### ST3-040 — AI dashboard aggregation used an inferred heterogeneous Future list

- **Severity:** High; Flutter type-inference compilation blocker.
- **Evidence:** `Future.wait` combined paged-row objects and a PostgREST query without an explicit common result type.
- **Fix authored:** changed the aggregation to `Future.wait<dynamic>(<Future<dynamic>>[...])`; existing typed extraction of each result is preserved.
- **Residual verification:** source inspection only; analyzer/build are deferred to the final verification stage.

### ST3-041 — Invoice-linked payment policy verification used invalid SQL qualification

- **Severity:** High; migration execution blocker.
- **Evidence:** the policy verification used `pg_catalog.position(...)`, although `position` is special SQL syntax and cannot be schema-qualified as a normal function call.
- **Fix authored:** use the SQL `position(...)` syntax and an uppercase search needle against `upper(...)`.
- **Production status:** the corrected form was used when applying the already-approved migration; this commit aligns the repository source with the applied SQL.

### ST3-042 — Durable automation did not enqueue a payment inserted directly as paid

- **Severity:** Medium; automation event coverage gap.
- **Evidence:** the trigger function only handled UPDATE transitions to `paid`, and the migration did not create the INSERT trigger on a fresh database.
- **Fix authored:** support INSERT rows already in `paid` status, retain UPDATE transition handling, and create an idempotent AFTER INSERT trigger. Regression assertions now check both the branch and trigger.
- **Production status:** the corrected function/trigger behavior was applied and verified in the approved Production migration.

### ST3-043 — Legacy task deletion policy remained permissive beside the scoped policy

- **Severity:** High; authorization-policy ambiguity.
- **Evidence:** the older `tasks_delete_permission` policy remained active alongside the newer team-manager policy.
- **Fix authored and applied:** migration `20261222190000_remove_legacy_task_delete_policy.sql` removes the legacy policy and asserts the scoped `tasks_delete_team_manager` policy remains. Production catalog verification confirmed the legacy policy is absent.
- **Regression coverage:** added a static catalog regression script for both policy conditions.

### ST3-044 — Existing widget test failure remains unresolved pending final test phase

- **Severity:** Medium; test-suite status unknown.
- **Evidence:** an earlier preview build reported a failure in `test/widget_test.dart`, but the available deployment log did not contain the assertion details needed to identify the failing expectation.
- **Disposition:** no speculative test change was made. Inspect the exact test output and fix only the demonstrated cause during the explicitly deferred final test phase.

### ST3-045 — Supabase leaked-password protection remains disabled

- **Severity:** Medium; account security hardening.
- **Evidence:** Supabase issue inspection reports leaked-password protection disabled. This is an Auth dashboard setting, not a database migration.
- **Disposition:** not changed through the database. Enable it manually in Supabase Dashboard → Authentication → Settings → Password Security. No passwords or user accounts were modified.

### ST3-046 — Vercel Preview deployments temporarily disabled for the controlled source upload

- **Severity:** Operational safeguard.
- **Evidence:** the project setting was updated before the Git branch write to prevent automatic Preview deployment creation.
- **Disposition:** keep Preview deployments disabled until the final test/build stage is explicitly authorized. No Production deployment, promotion, merge, or test/build was performed.


---

## Current-state superseding audit — 2026-12-25

This section supersedes historical branch/commit counts above where they conflict. Read-only verification was performed against the active Production project and the current development branch after the Phase 2 hardening work.

### Repository and Production migration reconciliation

- Current development branch: \`codex/phase2-ai-operations-completion\`.
- Reviewed branch head before this update: \`d331b890fcfbbb621c8ff1c8b7fcd5e8d85e4b38\`.
- Branch contains **265** migration SQL files; Production ledger contains **263** entries.
- **263/263** Production migration entries match branch files by exact version and name.
- Two branch-only migrations remain unapplied:
  - \`20261225190000_cleanup_expired_codex_ai_agent_memory\`
  - \`20261225190001_add_atomic_ai_agent_run_rate_limit\`
- No remote-only migration entries were found. These two migrations are source-only; their cron schedule, cleanup behavior, quota behavior, and function privileges are not active in Production until separately approved and applied.

### Live Production database security screen

Read-only catalog checks returned:

- **89/89** public base tables have RLS enabled.
- No public base table without RLS was found.
- No public RLS-enabled base table without a policy was found.
- **61** public SECURITY DEFINER functions exist.
- **37** are executable by \`authenticated\`; **0** are executable by \`anon\`.
- All 37 authenticated-executable SECURITY DEFINER functions have an explicitly empty \`search_path\`.
- Supabase Security Advisor currently reports a warning group for 37 authenticated-callable SECURITY DEFINER functions. This is an exposure inventory, not 37 confirmed vulnerabilities; the functions still require individual behavioral/call-site review.
- Supabase also reports leaked-password protection disabled (one warning), one private-schema RLS-enabled/no-policy informational finding for the intentionally private login rate-limit table, and 133 unused-index informational findings. Do not drop indexes without workload evidence.
- No critical-severity issue group was returned in the current Advisor snapshot.

### Edge Functions

- Production reports **12/12 Edge Functions ACTIVE**.
- \`codex-ai-agent-runtime\` is ACTIVE at version **2**, with JWT verification enabled.
- The deployed version 2 source does **not** contain the new \`consume_codex_ai_agent_run_quota\` call present in the current development branch. The latest branch AI runtime changes are therefore not live in Production.
- No Edge Function was deployed during this audit.

### Source fixes committed on the current development branch

- Commit \`a46f46d987a8745fcde70379f603dec74a6dcc77\`: corrected AI sales pipeline summaries so closed \`won\`/\`lost\` opportunities are excluded from open pipeline totals; constrained stage input to non-terminal values; added registry regression tests.
- Commit \`d331b890fcfbbb621c8ff1c8b7fcd5e8d85e4b38\`: tightened the IPv6 SSRF allowlist so the three IANA anycast exceptions inside \`2001::/23\` match their exact /128 addresses; added a negative regression vector and explicit positive cases.
- These tests are source artifacts only and were not run.

### Remaining release blockers and unverified work

1. Apply and verify the two pending AI migrations only after separate explicit Production approval.
2. Deploy the reviewed AI runtime source only after a separate explicit Edge Function deployment approval; verify required secrets and allowed origins first.
3. Run analyzer, unit/widget/Deno/SQL regression tests and supported platform builds only after separate approval; no tests/builds were run in this pass.
4. Complete role-based end-to-end acceptance for Owner/Admin/Employee and Sales/Marketing/Media, including success, denial, cancellation, and failure paths.
5. Complete the function-by-function SECURITY DEFINER call-site review and role-matrix evidence; current catalog checks establish zero anon EXECUTE and empty search_path for authenticated-callable functions, not full behavioral safety.
6. Backup/recovery remains a release blocker: no approved external destination, verified database + private Storage backup, secrets/configuration escrow, or restore drill.
7. Native leaked-password protection remains disabled on the current plan.
8. Social provider-side scheduled publishing remains unimplemented; publication URLs are evidence records only.
9. Cross-module offline support, OS-level background sync, full Gantt editing, project cost-allocation reconciliation, generic configurable workflow engine, and physical-device/browser acceptance remain incomplete.

### Change-control confirmation

- No Production SQL/migration was executed.
- No Edge Function deployment or secret change was made.
- No GitHub PR, merge, or main-branch push was made.
- No Vercel build/deployment was initiated.
- No test, analyzer, or platform build was run.
- No synthetic business records or test accounts were created.


---

## Current-state superseding audit — 2026-12-25, follow-up after branch hardening

This entry supersedes the previous Vercel and AI runtime status statements where they conflict.

### Source fixes and regression artifacts on the current branch

- Current reviewed head before this documentation update: \`9f3d84a8604fe08acee820ead172ef7b03b69e1c\`.
- \`a46f46d987a8745fcde70379f603dec74a6dcc77\`: open Sales pipeline summary excludes terminal \`won\`/\`lost\` opportunities; tool schema accepts only open stages; regression tests added.
- \`d331b890fcfbbb621c8ff1c8b7fcd5e8d85e4b38\`: IPv6 SSRF allowlist narrowed to the exact IANA anycast /128 exceptions; positive and negative regression vectors added.
- \`9f3d84a8604fe08acee820ead172ef7b03b69e1c\`: AI operations dashboard pagination is bounded to 5,000 rows per dataset with a one-row lookahead; the partial-data warning is now wired to actual truncation flags rather than hard-coded false values. The duplicate localization import in the AI assistant page was removed.
- Existing Stage 3 findings ST3-001 and ST3-002 are already corrected in the current source: the sidebar test expects the approved \`0xFF080A0F\` token, and the profile test exercises rendered provider data rather than a tautological string assertion.
- ST3-039 and ST3-040 source corrections are present. ST3-044 remains unverified because the historic failure record does not include the assertion output and no test run was authorized/performed.

### Vercel branch-specific safety and environment configuration

- Project: \`codex-system\` (\`prj_Ihn4nrjGmrA7uScGXsLfTbabfYMU\`).
- The Ignored Build Step is now a branch-specific condition: the exact branch \`codex/phase2-ai-operations-completion\` exits with code 0 (skip); all other branches exit with code 1 (continue).
- Verified by deployment \`dpl_78XqCNhj6JduN15TFYTB8aDzKWSp\`: Vercel logged the configured command and explicitly reported that the deployment was canceled because the Ignored Build Step returned exit code 0. No dependency installation or application build was run for that commit.
- Added branch-scoped Preview environment variables: \`SUPABASE_URL\`, \`SUPABASE_PUBLISHABLE_KEY\`, and \`APP_ENV=preview\`. Values are restricted to the named development branch; Production variables were not changed.
- The earlier deployment \`dpl_6LMEoZE7BWZH8fqDaVsUJLTu4Rdz\` remains in ERROR with the recorded missing-\`SUPABASE_URL\` message. It was not retried. The new variables prepare a future preview, but no successful preview has been verified.
- Important quota note: Vercel documents that deployments canceled by the Ignored Build Step still count as deployments, even though the application build is skipped. Avoid unnecessary pushes while the Hobby deployment quota is constrained.

### Live Production Supabase recheck — read-only

- Production migration ledger: 263 entries. Development source: 265 SQL migration files. All 263 Production entries match an exact source version/name; there are no remote-only entries. Exactly two source migrations remain unapplied:
  - \`20261225190000_cleanup_expired_codex_ai_agent_memory\`
  - \`20261225190001_add_atomic_ai_agent_run_rate_limit\`
- Public schema: 89/89 base tables have RLS enabled; no public base table without RLS and no RLS-enabled public table without a policy was found in the catalog screen.
- Public SECURITY DEFINER inventory: 61 functions; 37 are executable by \`authenticated\`, zero by \`anon\`; all 37 authenticated-executable functions have an explicitly empty \`search_path\`. The 37 Advisor warnings remain an exposure inventory requiring function-by-function behavioral acceptance, not 37 confirmed exploitable vulnerabilities.
- Advisor also reports leaked-password protection disabled, one INFO for the intentionally private login rate-limit table, and 133 unused-index notices. Do not drop indexes based on usage counters alone.
- Production reports 12/12 Edge Functions ACTIVE. \`codex-ai-agent-runtime\` is active at version 2 with JWT verification enabled.
- AI runtime data inventory: **0 configured Agents, 0 Agent tools, 0 runs, and 0 pending approvals**. The two new AI migrations are not active: the private run-rate-limit table and expired-memory cleanup function are absent from Production. Current branch runtime changes have not been deployed.
- No Production SQL, data, permissions, secrets, cron schedules, or Edge Function deployments were changed in this follow-up.

### Remaining blockers and scope boundaries

1. The two pending AI migrations and the latest AI Edge Function source need separate explicit Production approval before activation.
2. No Agent profiles/tools are configured in Production; no end-to-end Agent run, approval, or tool execution has been accepted.
3. Backup/restore remains unverified: no approved off-site destination, database/Storage backup, secret/configuration escrow, or restore drill exists. Do not copy private business files or customer data to GitHub.
4. Native Supabase leaked-password protection remains disabled on the current Free plan; app-side screening is only a partial mitigation.
5. Role-specific runtime acceptance, full regression tests, analyzer, Web/Windows/Android release builds, and physical-device/browser checks remain outstanding. The current Android workflow produces a debug/internal APK, not a signed public release.
6. Full offline business-data mode and background synchronization are not implemented; the product remains online-only apart from the bounded task-status outbox.
7. Provider-side scheduled social publishing remains unimplemented and is deliberately not changed in this pass. Social OAuth connections, tokens, accounts, and content were not touched.
8. Subscription tracking remains manual; no automatic renewal charge or invoice is claimed.
9. The previous Vercel failure is not cleared until a future explicitly approved Preview build succeeds.

### Change-control record

- No GitHub PR, merge, or main-branch push.
- No Production migration, SQL mutation, seed data, or business-record write.
- No Edge Function deployment, secret change, or Production release.
- No Vercel application build or Production deployment. One branch deployment record was canceled by the verified ignore command; it still counts toward Vercel deployment quota.
- No Flutter/Deno/SQL tests, analyzer, or platform build was run.


### Follow-up corrections from live Production verification — 2026-12-25

- **ST3-023 (role/department transition): resolved in Production.** Read-only inspection of \`public.set_codex_user_role(text,text)\` confirmed that the Owner-only RPC deletes the target user's department-scoped permission-template assignments, clears department when promoting to Admin, and only carries a supported Sales/Marketing/Media department when assigning Employee. The active trigger rejects invalid role/department combinations. No account was changed.
- **ST3-033 (subscription lifecycle): partially resolved in Production; earlier “manual tracking only” statement is stale.** The live daily Cairo-time cron job \`codex-subscription-invoice-generation\` is active at 00:15. Its SECURITY DEFINER function uses an empty search_path, an advisory transaction lock, row locks with SKIP LOCKED, and an idempotent unique invoice key per subscription/billing period. It creates draft renewal invoices, advances the next billing date, and expires subscriptions beyond end_date. The last three daily runs (Dec 23–25) succeeded. It does **not** charge a payment method or automatically collect money; reminders and payment collection remain outside this automation.
- **ST3-037/ST3-038:** the source migrations for assignment locking and atomic assignment + first schedule generation are present in the reconciled Production migration history. This establishes deployment of the source version, not a concurrency/rollback integration test.
