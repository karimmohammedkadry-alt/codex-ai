# CODEX Completion Roadmap — Two Phases

**Working branch:** `codex/phase2-ai-operations-completion`  
**Baseline:** `phase67/employee-hr-completion`

This is the active completion plan. It replaces the former three-stage roadmap. It is an implementation plan, not a claim that every item is complete.

## Permanent scope decisions

- The product remains Flutter + Supabase for this completion cycle. No Tauri migration is included.
- Keep CODEX identity, current visual direction, working business data, and existing routes. Redesign incrementally; do not randomly replace the product identity.
- Existing social pages and connected-account state remain untouched. No new social linking, OAuth, provider sync, or social redesign.
- No employee leave/holiday module.
- **Electronic signatures are permanently out of scope.** Do not build signing UI, signature-provider integrations, signing URLs, provider webhooks, or signature approval flows. Contracts remain ordinary business records with document upload, download, version history, and audit history. Legacy signature tables and permission keys were removed from Production by migration `20261222234129_remove_legacy_electronic_signature_schema.sql`; no signing workflow is in scope.
- Do not run Flutter tests, analyzer, builds, production SQL/migrations, deployments, or merges unless the owner separately authorizes them.
- Do not merge to `main` or deploy Vercel Production without separate explicit approval.

## Phase 1 — Complete the core business system

**Goal:** Every human role can use the right screens and complete the core CODEX operating workflows with reliable data, permission enforcement, and a consistent interface.

### 1. People, roles, and permissions
1. Preserve the hierarchy: Owner, Admin, Employee.
2. Employee departments: Sales, Marketing, Media (legacy database key `social` remains for compatibility).
3. Give each department a distinct workspace and department-specific shortcuts, while respecting per-user permission overrides.
4. Review every route, navigation item, read, write, export, assignment, and destructive action against the role/department permission matrix.
5. Keep Owner-only user administration and protected Owner role handling.
6. Confirm Supabase RLS/RPC enforcement independently of client-side navigation.

### 2. Clients, CRM, and sales
1. Close the client lifecycle: intake, assignment, ownership, contact details, activity history, follow-up dates, and client status.
2. Close CRM activity capture, outcomes, follow-ups, overdue states, and timeline accuracy.
3. Close sales opportunities, quotation creation/approval, contract conversion, and invoice creation.
4. Keep quote/invoice creation and quote acceptance transitions atomic.
5. Make employee ownership visible without exposing staff-directory data to users who lack permission.

### 3. Tasks and projects
1. Complete task ownership, filters, assignment, editing, due dates, attachments, and status transitions.
2. Preserve each task dependency's own type and lag when editing dependency sets.
3. Enforce finish-to-start, start-to-start, finish-to-finish, and start-to-finish dependencies, including lag intervals.
4. Prevent task start/completion when its prerequisites are not satisfied.
5. Add server-side dependency enforcement; client-side validation alone is not a security boundary.
6. Complete dependency visibility and project timeline acceptance on real project records.

### 4. Contracts, documents, invoices, and payments
1. Keep contract creation, status, value, dates, client/project links, and document attachment.
2. Preserve document version/replacement lineage, uploader identity, timestamps, and signed-URL issuance audit.
3. Do not add or retain an electronic-signature workflow.
4. Complete invoice balances, payment receipts, references, attachments, and reversal review.
5. Prevent duplicate reversals and reversal amounts exceeding eligible paid balances.
6. Clearly distinguish an internal payment reversal from an actual external bank/payment-gateway refund.

### 5. Design and platform consistency
1. Complete the shared CODEX design system across the 33 registered routes.
2. Review Arabic/English, RTL/LTR, light/dark/system, desktop/tablet/mobile, loading/error/empty states, and permission-specific screens.
3. Keep existing social screens unchanged.
4. Review Web, Windows, and Android workflows without claiming release readiness until artifacts are verified.
5. Record offline/sync as a separate architecture gap; the current application is online-first. Only task-status updates have a limited encrypted local outbox; clients, projects, CRM, finance, attachments, and the broader workspace do not provide full offline operation or OS-level background synchronization.

### 6. Security and operations
1. Review RLS, grants, RPCs, SECURITY DEFINER functions, Storage policies, session handling, and permission overrides.
2. Review audit coverage for sensitive operations and administrative changes.
3. Verify backup schedule, retention, and a real restore drill before production readiness.
4. Resolve the outstanding security-advisor findings with evidence; do not describe the system as vulnerability-free.

### Phase 1 acceptance
- Owner/Admin/Employee and Sales/Marketing/Media experiences are accepted screen-by-screen.
- Every visible action has a real outcome and server-side authorization.
- Client → CRM → sales → contract/document → invoice/payment workflows are traceable.
- Task dependencies are enforced server-side, not only in Flutter.
- Contract documents preserve version lineage and audit signed-URL issuance; actual file-download completion is not confirmed. There is no signing feature.
- Core screens pass the agreed visual review matrix.
- Known security and backup gaps are documented and resolved or explicitly accepted.

## Phase 2 — AI operations, intelligence, and final readiness

**Status: IN PROGRESS.** The Phase 2 runtime implementation contract is at `docs/CODEX_PHASE2_AI_RUNTIME_IMPLEMENTATION.md`. The code-owned tool allowlist, server-side runtime, Flutter Agent console, lease handling, CORS-origin controls, rate limiting, and expired-memory cleanup are implemented in the development branch. Production `codex-ai-agent-runtime` is deployed as version 4 with JWT verification enabled. Production migrations `20261225193131` and `20261225193136` are applied; the five-minute cleanup schedule is active and the per-user quota is enforced before Gemini calls or run creation. Production currently has zero configured Agent profiles and zero Agent tools, so end-to-end Agent execution remains blocked on an approved Agent definition and owner-managed Gemini secret. This status supersedes the historical version-1 note.

**Goal:** Turn the AI foundation into controlled digital workers and finish the system's management and release-readiness layer.

### 1. AI Agent execution
1. Complete Agent profiles, department scopes, tool registry, strict input/output schemas, and permission declarations.
2. Build a server-side execution runtime; never execute privileged business actions directly from the Flutter client.
3. Re-check the signed-in user's permissions for every tool invocation.
4. Add scoped memory with source references, retention, and clear separation between session context and durable business/user context.
5. Require human approval for writes and sensitive actions.
6. Add idempotency, cancellation, retries, timeouts, failure recovery, and complete audit traces.
7. Support specialist Agents only where each has a real job and distinct permission boundary.

### 2. AI Operations and management intelligence
1. Connect Agents to authorized CRM, clients, tasks, projects, sales, finance, and reporting data.
2. Add Agent run monitoring, tool-call traces, approvals, usage, latency, error, and cost metrics.
3. Build role-aware management dashboards and reports with traceable source records.
4. Develop the 3D Office to show human employees, Agents, assignments, and activity without inventing activity data.

### 3. Final reliability and release readiness
1. Complete the security review and backup/restore drill.
2. Review observability, rate limits, data retention, and incident recovery.
3. Verify Arabic/English, RTL/LTR, themes, accessibility, and responsive behavior across supported screens.
4. Verify Web, Windows, and Android release pipelines, signing, secrets, and environment separation.
5. Produce release checklist, rollback plan, known-issues register, and owner sign-off.
6. Deploy to Production only after separate explicit approval.

### Phase 2 acceptance
- Agents execute only approved tools within the current user's authorized scope.
- Every run, approval, tool call, failure, and cost is observable.
- Management dashboards use traceable data and distinguish facts from estimates.
- Backup recovery and platform release checks are demonstrated, not assumed.
- Production rollout has an explicit owner approval.

## Historical implementation snapshot — 19 December 2026

The notes from this date are retained in Git history only and are superseded by the verified 25 December implementation notes below. In particular, server-side task dependency enforcement and legacy electronic-signature schema cleanup were subsequently completed in Production. Do not use the historical findings below as the current release checklist.

### Current implementation notes — 25 December 2026

- Production Supabase has 88 public tables, and all 88 have RLS enabled.
- Historical note: this snapshot originally recorded 246 migrations; it is superseded by the current 249/249 exact source-to-Production inventory below.
- Finance selectors, subscriptions, sales employee lookups, calendar sources, social analytics, AI operations metrics, chat contacts/unread counts, and attendance shift/schedule datasets now load in stable pages instead of silently stopping at fixed row caps.
- Task dependency checks now use actual task start timestamps through the Production `tasks.started_at` column and its status-transition trigger.
- Client timeline loading and AI finance insights were also aligned with complete paged data and net-of-approved-reversals calculations.
- The legacy Admin account's invalid `department='Admin'` value was normalized to null in Production; the existing directory-sync trigger updated `chat_contacts` consistently.
- Legacy electronic-signature tables and permission keys are absent from Production after the reviewed cleanup migration `20261222234129_remove_legacy_electronic_signature_schema.sql`; the contract status constraint no longer includes a signature-pending state.
- Client details now expose permission-scoped assignment history, and assignee directory enrichment is paginated. Production currently has no client-assignment history rows.
- All 75 database permission keys match the 75 Dart permission keys. The Owner-only permission editor no longer offers an inapplicable override action on Owner cards.
- Role/navigation review aligned client-side permission-template loading with the database: inactive templates and department-mismatched templates no longer contribute to the navigation policy. A dedicated unit test covers active/global, matching-department, mismatched-department, null-department, and inactive cases; tests remain deferred until final verification.
- Desktop navigation now exposes the unified calendar and attendance shift schedules, both filtered by the same route permission policy used by the router and mobile navigation.
- Department defaults are intentionally restrictive: Marketing has 15/69 allowed permissions, Sales 17/69, and Media 13/69. All three departments explicitly deny finance, subscriptions, user administration, settings administration, client deletion/import/export/assignment, contracts management, attendance management, audit access, and WhatsApp administration. Sales defaults permit assigned-client updates and CRM management; Marketing defaults permit social viewing but not content create/edit/schedule/publish/delete; Media defaults permit social module management but not those granular content actions. No active Employee accounts currently exist in Production, so these defaults have not been validated against real employee workflows. Do not broaden these grants without Owner approval; confirm the intended Sales pipeline and Marketing/Media content responsibilities before changing department defaults.
- Sales-to-cash static audit: Production currently has 264 clients and zero opportunities, quotations, contracts, invoices, payments, or payment reversals. The database RPCs and RLS policies enforce active-account/permission checks, quote-to-client/opportunity consistency, accepted-quote-only contract/invoice creation, immutable issued commercial terms, invoice payment balance/idempotency, and two-person payment-reversal review. Invoice status transitions prevent manually marking a draft as paid or cancelling an invoice with recorded payments. The relevant RPCs are executable by authenticated users and not by anon.
- **Owner decision required before role acceptance:** the Sales department currently has `sales.view=true` but `sales.manage=false`. Creating opportunities, changing opportunity owner/stage, creating quotations, and changing quotation status all require `sales.manage` in both the UI and database. Therefore the default Sales employee can view scoped opportunities and log permitted CRM activities, but cannot operate the core opportunity/quotation workflow. Granting the existing broad `sales.manage` permission also grants broader pipeline management (including opportunity deletion); a narrower own-record create/update permission model would be safer. Do not silently widen this permission.
- Sales quotation UI now supports adding/removing multiple line items and sends the full line-item array to the existing atomic database quotation RPC; the database remains authoritative for totals and validation.
- Production migration `20261225014202_guard_initial_contract_state_and_creator` adds a BEFORE INSERT guard to contracts: every new contract must start as `draft`, and `created_by_uid` must match the current active authorized CODEX user. The existing database status-transition guard remains in place for later transitions. The migration is present in the branch with the exact Production ledger version; the final source and Production inventories now contain 249 matching migrations.
- Production migration `20261225014255_enforce_initial_quote_and_invoice_draft_states` adds database BEFORE INSERT guards so new quotations must start as `draft` and be created by the active authorized Sales user; new invoices must start as unpaid drafts. This closes direct-Data-API bypasses of the accepted-quotation and payment-ledger workflows. Subscription billing was checked: its worker also creates invoices as draft with zero paid amount, so the guard preserves that path. Migration `20261225014330_revoke_direct_execution_initial_state_guards` removes direct EXECUTE from PUBLIC, anon, authenticated, and service_role on the two new SECURITY DEFINER trigger functions. The final source and Production inventories each contain 249 matching migrations with no version drift.
- Production data is empty for the sales-to-cash entities listed above, so runtime end-to-end acceptance cannot be evidenced from real records. No synthetic production transactions were created; use the final approved verification plan without a test environment.
- Current Supabase issue scan (2026-12-25): no warning-level Performance or Health findings; Security reports leaked-password protection disabled and 34 authenticated-callable `SECURITY DEFINER` functions. Catalog review confirms all 34 have an empty `search_path`, none are executable by `anon`, and each contains an account/role/permission or self-ownership guard. This explains the linter warning but does not replace function-by-function authorization review. Leaked-password protection remains a configuration item and was not changed.
- Finance reporting currently reads the canonical `client_payments` ledger only; Production currently has no payment rows, so double-counting behavior cannot be validated against live payment examples.
- Contract-to-project conversion audit (Production): `create_project_from_contract(uuid)` requires an active account plus `contracts.manage` and `projects.manage`, locks the contract row, accepts only active contracts, rejects already-linked contracts, creates the project with the same client and contract title/description, then links the contract to the new project in the same transaction. The `projects` AFTER INSERT trigger seeds eight lifecycle phases (planning, analysis, design, development, QA, bug fixing, deployment, delivery). No tasks or task dependencies are auto-created; this is intentional project setup rather than a full work-breakdown migration. The RPC is SECURITY INVOKER, has an empty search_path, is executable by authenticated and not anon. Project financial baseline is copied into `project_financials` only when the converting user also has `finance.manage`; otherwise project creation still succeeds without that financial row. This permission-dependent omission is a known handoff limitation to resolve in the finance/project ownership design, not a reason to widen permissions silently. Production currently has no contract/project rows to demonstrate an end-to-end conversion.
- Project task-assignment boundary audit (Production): `create_codex_project_task_atomically` requires an active account and `tasks.manage`; only project owners/members or users with `tasks.manage_team` can create tasks, and assigning to another employee requires `tasks.manage_team`. The RPC auto-adds the assignee to `project_members` only if the caller also has `projects.manage`. Because project SELECT requires project ownership/membership (or project management), a team task manager who lacks `projects.manage` can create a task for a non-member who can read the assigned task but may not see the parent project workspace. This is a role-workflow gap requiring an explicit design decision: either ensure team task managers also have project membership-management authority, or implement a narrowly scoped server-side membership handoff. No permissions or policies were broadened in this audit.
- Role/permission production audit (25 December 2026): the permission catalog contains 75 keys. The resolver order is: inactive/unknown user deny; `users.manage` is Owner-only; Owner receives all other keys; explicit per-user override wins; then an active, department-compatible assigned template; then department defaults for Members in Sales/Marketing/Media; then role defaults; otherwise deny. Template assignment/override tables currently contain zero rows and there are zero active Member/Employee accounts, so department and employee screens cannot be accepted with a real employee session yet. Production currently has two active Owners and one active Admin, all with null department. Role defaults: Owner 70/70; Admin 59 allowed and 10 denied out of 69; Member 24 allowed and 36 denied out of 60. Admin explicitly lacks audit.view, clients.delete, finance.manage/view, infrastructure.manage, reports.generate_weekly, settings.manage, subscriptions.manage/view, and users.manage. The department defaults remain restrictive: Sales 17/69, Marketing 15/69, Media 13/69 allowed. Several keys absent from a role/department default resolve to deny unless supplied by an authorized override/template. No defaults or grants were changed.
- User administration boundary audit: `app_users` SELECT RLS permits only self or a caller with `users.manage`; this is intentionally Owner-only under the current policy. Role changes, department changes, activation/deactivation, permission overrides, and template administration use SECURITY DEFINER RPCs with empty search_path and explicit Owner checks; `users.manage` cannot be delegated. Role changes cannot assign Owner or modify the caller's own role; department assignment is limited to active Members and the three supported departments; deactivation protects the last active Owner and revokes the target's Auth sessions. These are server-side controls, not just hidden UI actions. Admin's broad non-finance operational defaults remain a product/least-privilege review item, but no change was made without Owner direction.
- Task/project lifecycle audit (Production): task-dependency trigger rejects missing/cross-project task pairs and recursive cycles; dependency rows enforce one pair per task pair, non-negative lag up to one year, and one of the four supported dependency types. Server transition guard blocks task advancement until the relevant predecessor condition and lag are met: finish-to-start/start-to-start on start, finish-to-finish/start-to-finish on completion. Actual predecessor starts use server-authored `started_at`; completions use server timestamps. Moving a task between projects is blocked while it participates in dependencies. Project completion is guarded server-side and requires all project tasks done/cancelled, all phases completed, all QA cases passed, all bugs closed, and each environment's latest deployment succeeded. Completed projects also freeze child task/phase/QA/bug/deployment mutations until reopened. These guards use empty search_path and server-side trigger execution. Current Production counts remain zero for projects, tasks, dependencies, phases, QA cases, bugs, and deployments, so no live end-to-end workflow can be demonstrated; no synthetic Production data was created.
- Navigation authorization audit (25 December 2026): GoRouter checks the current access policy before protected routes and fails closed to an unavailable/denied screen; the workspace search already filters its page entries by the same policy. A UI mismatch was found in both the mobile “More” sheet and expanded desktop sidebar: their module links were rendered without permission filtering, although direct route access was blocked. Updated `lib/app/app_shell.dart` so every mobile menu item and every desktop sidebar item/group is filtered by `allowsLocation`; the Owner-only `/users` link now follows `users.manage` in both layouts. The collapsed desktop sidebar was already filtered. This is navigation UX hardening only; it does not replace Supabase RLS/RPC authorization. Static source checks confirmed all 24 mobile menu items and all 24 individually permission-gated desktop sidebar entries are filtered; the Social entry is additionally protected by its enclosing permission-gated group. Flutter analyzer/tests/builds remain deferred to the final verification pass.
- ERP permission-scope audit (25 December 2026): the `/erp` route can legitimately be opened by finance/subscription-only users, while the ERP page previously queried `projects` and rendered a project summary unconditionally. Production `projects_select_permission` requires `projects.view` plus project scope, or `projects.manage`; a finance-only/subscription-only user could therefore receive an avoidable RLS error and see a project tile they cannot use. Updated `erp_page.dart` to request and render project summary data only when the current policy grants `projects.view` or `projects.manage`; finance and subscription panels remain independently permission-gated. No database grants were changed.
- Permission catalog parity check (25 December 2026): compared all Dart `permissionKey` mappings in `access_policy.dart` with the live Production `public.permissions` catalog. Both contain 75 keys; there are no missing app mappings, unknown database keys, or duplicate Dart mappings. This verifies key-name parity only, not runtime employee acceptance or per-screen action behavior.
- Settings route/menu consistency: `/settings/excel-training` accepts either `settings.manage` or `clients.import`, but the Settings page previously displayed its entry only for `settings.manage`. Updated the entry visibility to match the route guard, so authorized importers can discover the tool without gaining any additional permission.
- Excel importer discoverability: the training/import route is intentionally authorized by `clients.import` or `settings.manage`, and Production RLS permits importers to read their own import batches and templates. An importer without `settings.view` could reach the route directly but had no visible navigation entry. Added the route to mobile More, desktop sidebar, and workspace search, each filtered through `allowsLocation('/settings/excel-training')`.
- Desktop Excel import route mapping: the new sidebar item is rendered through `_SidebarUtility`, which resolves its route from the label. Added the missing `_menuRoute` mapping and English label translation so the authorized item is not filtered as an unknown route on desktop.
- Latest automated verification snapshot (25 December 2026, commit `f704e576f6411647320a3df58c8b3ad91cffc178`): Flutter analysis and unit/widget tests passed; Web release build passed; Edge Function verification passed. Windows Desktop and Android APK jobs were still running at the last status check. These workflows build/verify artifacts only; no Vercel deployment, Supabase migration, or Edge Function deployment was initiated. PR #38 remains open as Draft against `main` and is not merged.
- Excel import RLS alignment: Production allows `excel_import_templates` reads to `settings.manage` or `clients.import`, but `client_import_batches` reads require `clients.import`. The page previously loaded both in one try block, so a Settings-only template manager hit an RLS error and lost the already-readable templates. It now loads import history only for `clients.import` users while allowing Settings managers to load/manage templates independently.
- Target review action visibility: Production lets `reports.view_all` users read all target submissions, but only `targets.manage` users may approve/reject them. The UI previously showed review controls for any submission not created by the current user, including read-only report viewers. The control now requires the same `canManage` condition used by the page's manager actions (`targets.view` + `targets.manage`) and still blocks self-review.
- CI test follow-up: Flutter analysis passed on commit `1fc3dd0fb325164d58a4401d94318ea807b871e9`, after which GitHub Actions ran the widget/unit tests automatically and reported six failures. Four AppShell failures came from tests assuming Arabic labels while their `MaterialApp` had no Arabic locale, plus a restricted-user expectation that ignored the always-available Profile route. Updated the test fixtures to Arabic and the restricted-navigation assertions to reflect the Profile-only Control group. A separate Excel export test exposed a real omission: the employee export column map lacked `username`; added that column. The access-policy test now expects `/profile` as the fallback after the only module permission is excluded. No tests were manually run in this chat.
- AppShell test locale follow-up: the first fixture update set `locale: ar` but left `MaterialApp`'s default supported locales unchanged, so Flutter resolved the test locale back to English. Added Arabic and English to `supportedLocales` in all four shell tests; the prior CI run had no remaining Excel-export or access-policy failures, leaving only these four locale-dependent AppShell cases.
- AppShell localization delegate follow-up: CI confirmed the Arabic locale was declared but the test `MaterialApp` still lacked Material/Cupertino localization delegates, causing `No MaterialLocalizations found` during NavigationRail/NavigationBar rendering. Added `GlobalMaterialLocalizations.delegates` to the four shell fixtures; the next automatic run will confirm the result.
- Restricted-navigation fallback: the responsive shell previously fell back to the Home tab when a user had no permission for any of the six primary tabs, even if they could open a secondary module such as Reports or Attendance. Updated the tablet/mobile fallback to use the first permitted primary destination, or the always-available personal profile when none exists; it no longer advertises an inaccessible Home route.
- Calendar permission alignment: Production RLS allows scoped task reads for `tasks.manage` users and project reads for `projects.manage` users, while the Calendar page previously loaded those event types only for `tasks.view`/`projects.view`. Updated its loaders to honor the corresponding manage permissions as well; the result remains limited by the existing row-level policies. No database grants were changed.
- Reports task-scope alignment: Production `tasks_select_permission` permits `tasks.manage` users to read their own assigned/created tasks (or team scope when `tasks.manage_team` is also granted). The Reports page previously treated `tasks.manage` as no read access and omitted those scoped task metrics. Updated the report snapshot to include manager-scoped tasks; RLS remains the row-level boundary.
- PR #38 remains open and draft. No merge, Vercel build/deployment, or Edge Function deployment was performed.
- CI auto-trigger note (25 December 2026): GitHub Actions automatically queued from a PR branch synchronization; these runs were not manually started. On the older head `4bee55590c7bc332a593a3f300a7e2e7d4434d7c`, Edge Function verification passed, Flutter analysis failed and therefore unit/widget tests were skipped, Web/Windows builds failed, and the Android debug APK run was cancelled. The analyzer log exposed source issues in localization dictionary interpolation, const widget declarations, an integrations dialog parenthesis, nullable task due dates, a PDF builder context shadow, a pagination offset type, and a stray BOM. Follow-up source fixes were committed in `2d33731883b3eb3028deb3b6a2f3f3512b8d25ae` and `331b7718c6928797317c6ba2d0527de529c377b2`. Those fixes have not yet been re-run through analyzer/build CI; final verification is still pending.
- Analyzer follow-up: a later automatically queued Flutter verification on source head `331b7718c6928797317c6ba2d0527de529c377b2` reduced the reported analyzer errors to two instances of the same remaining `const Align` issue in `projects_page.dart:367`. Removed that final invalid `const`; the updated branch has not yet been re-analyzed. Unit/widget tests remained skipped because analysis failed before the test step.
- Final const-expression correction: the follow-up analyzer still reported two `const_eval_method_invocation` errors at `projects_page.dart:367`; the previous automated replacement had missed the actual `const Align` ancestor because of indentation. Removed the remaining `const Align` directly. This correction is committed below; it still requires the final analyzer/build verification.
- Contract-to-project action visibility: the contract card previously showed “Create project” to every `contracts.manage` user, although the server RPC requires both `contracts.manage` and `projects.manage`. Added a combined `canCreateProject` gate to the button; the RPC-side permission check remains unchanged.
- Role-based home permission alignment: Production `tasks_select_permission` grants `tasks.manage` users scoped reads (assigned/created tasks, or team scope with `tasks.manage_team`). The management Home and Employee Workspace previously loaded tasks only for `tasks.view`, so manager-only task scopes were omitted despite being readable. Both now load tasks when either read permission applies. The management Home notification shortcut is also hidden unless `notifications.view` is granted, matching its protected route.

**Phase 1 remains INCOMPLETE.** The remaining work includes role-by-role acceptance, complete backup/restore evidence, and final security/UX acceptance. Contract version lineage and signed-URL issuance audit are implemented; actual download completion is not independently verified. Legacy signature schema cleanup is complete.

## Working discipline

For every module: **Inventory → implement evidenced gaps → review → acceptance**.  
For every schema change: prepare and review a migration on the active branch, then apply it to Production only within the Owner's explicit migration authorization for this completion cycle. This does not authorize Edge Function deployments, application deployments, or PR merges.  
For every release: Preview validation and Production rollout are separate decisions.  
Do not claim completion without recorded evidence.

- Knowledge manager route parity: Production `knowledge_articles_read` and `knowledge_article_revisions_read` policies explicitly allow `knowledge.manage` users to read all knowledge articles/revisions, but `/knowledge` navigation previously required only `knowledge.view`. A user granted management without the separate view key could write through RLS but was blocked from opening the page. Updated the route gate to accept either read or manage permission and added a manager-only regression test; no database permissions changed.

- AI dashboard permission-aware loading: Production RLS gates the AI page's source tables independently (`tasks.view`/`tasks.manage`, `projects.view`/`projects.manage`, `sales.view`/`sales.manage`, `finance.view`, and `subscriptions.view`/`subscriptions.manage`), while `/ai` is gated only by `ai.view`. The page previously fetched every dataset in one `Future.wait`, so an AI-only user could lose the whole page on an unrelated finance RLS denial, and row-scoped task/project/sales/target data could be presented as company-wide totals. The page now skips datasets outside the user's permissions, displays an explicit restricted-data warning, marks unavailable metrics as unavailable rather than zero, and labels visible records as permission-scoped. No RLS grants were widened.

- Notifications list consistency: Production currently has 10 notifications, while the page initialized its older-page flag as true and displayed a “load older” action even when the first page had fewer than 100 rows. The page now derives the initial more-pages state from the actual first-page size, and marking an item read also updates locally cached older-page items so they do not remain visually unread after the database update. RLS remains recipient-only.

- AI restricted-data localization: added English translations for all new permission-scope warnings, unavailable metrics, and scoped recommendations; dynamic labels now use translated prefixes/suffixes rather than falling back to Arabic in English mode.

- Navigation fallback route audit: `viewTeam` is a scope permission used by team-target and directory workflows, not a standalone screen. The policy resolver previously treated `/team` as a valid route and listed it as a fallback, but the GoRouter has no `/team` route; a user granted only `team.view` could therefore be redirected to a non-existent page. Removed the phantom route from access checks and fallback candidates; the personal profile remains the safe fallback. Added a regression test.


## Verified live status update — 25 December 2026 (Phase 2 follow-up)

This section supersedes earlier Phase 2 notes above that described the Agent runtime migrations as pending and the deployed runtime as older than the branch source.

- Applied to Supabase Production: migration `cleanup_expired_codex_ai_agent_memory` (ledger version `20261225193131`) and `add_atomic_ai_agent_run_rate_limit` (ledger version `20261225193136`). The migration ledger now includes both entries.
- Verified in Production: private rate-limit table exists; quota RPC exists; cleanup function exists; active `codex-ai-agent-memory-expiry` cron job is scheduled every five minutes.
- Verified quota grants: `anon` and `authenticated` cannot execute the quota RPC; `service_role` can. Authenticated clients cannot execute the cleanup function.
- A rollback-contained SQL smoke test verified that the first quota request is allowed and the next request over the one-request test limit is denied. The temporary test row was rolled back and confirmed absent.
- Deployed `codex-ai-agent-runtime` from the current Phase 2 branch as Production Edge Function version 4 with JWT verification enabled. The deployed source contains the atomic quota call before run creation/Gemini usage and returns HTTP 429 with a retry hint when the quota is exceeded.
- The cleanup function was manually invoked and returned zero deleted rows; no expired memory records existed at the time. The scheduled job is active, and its first recorded scheduled execution at 2026-12-25 19:35 UTC completed with status `succeeded`.
- Production Agent inventory remains empty: 0 Agent profiles, 0 configured tools, 0 runs, and 0 approval records. No default Agent was seeded because no Agent owner/configuration and no verified Gemini secret status were available; runtime deployment alone does not make the Agent feature usable.
- GitHub draft PR #39 was opened for review: https://github.com/karimmohammedkadry-alt/codex-ai/pull/39. It is not merged. The comparison reports 338 changed files and 50,005 additions / 4,748 deletions; do not merge without full diff and CI review.
- GitHub Actions verification on PR head `5d197e247e10d182ab29503a44357613bd2f98a9` completed successfully: Edge Function Deno type-check, Flutter analyze, Flutter unit/widget tests, Web release build, Windows release build/package, and Android internal test APK build/upload all passed. Artifacts are available from runs `51837494431` (Web + Windows) and `51837494498` (Android internal APK), with GitHub's configured artifact expiry. These are CI artifacts, not a signed public Android release or deployed web preview.
- Vercel reported the free daily deployment limit exceeded (more than 100 deployments in 24 hours); the Phase 2 preview did not build successfully. The existing production deployment remains separate from this branch.
- The project remains online-only. No verified database/Storage off-site backup or restore drill exists on the current Free plan; the backup audit still requires an approved destination and retention policy. No Android signed release artifact or full browser/device acceptance has been verified.
- Security catalog review of the 37 authenticated-executable SECURITY DEFINER functions confirmed all 37 have an empty/fixed `search_path` configuration and none are executable by `anon`. Thirty-six definitions directly reference the authenticated CODEX actor helper or `auth.uid()`, while one uses the active-account helper; 24 include explicit permission/role-gate markers and 20 include an active-account check. A coarse definition screen found no obvious function lacking both identity and authorization markers, but this is not a substitute for per-function adversarial testing. No blanket revokes were applied. Leaked-password protection remains disabled due to the current Supabase plan limitation; the private login rate-limit table's RLS-without-policy notice is intentional.

**Phase 2 status:** AI runtime rate limiting, memory cleanup scheduling, and deployment are implemented in Production. Phase 2 is **not release-ready** until Agent configuration/Gemini secret availability, end-to-end execution, CI/tests, backup/restore, Android signing, UI/device acceptance, and the outstanding security review are demonstrated. No claim of full completion or launch readiness is made by this update.


## Current execution status — 25 December 2026

**Active branch:** `codex/phase2-ai-operations-completion`  
**Current reviewed commit:** `71d81ac496dad56aeb8ba58cc12da91b9303a621`  
**Draft review:** [PR #39](https://github.com/karimmohammedkadry-alt/codex-ai/pull/39), not merged.

### Work completed or already present in this branch
- Phase 2 AI runtime hardening, atomic per-user quota, bounded expired-memory cleanup, and dashboard truncation disclosure.
- Phase 1 functional sweep for project schedule baselines, project expense attribution, Knowledge review, automation editor, and unified approvals.
- Audit Logs use paginated server-side retrieval; internal Chat has older-message pagination; Notifications use paginated retrieval. Earlier Stage 3 notes describing these as fixed-size-only are historical and superseded by the current source.
- Offline support remains intentionally limited to an encrypted task-status outbox and bounded encrypted Tasks snapshot. Other modules are online-only; no OS-level background worker exists.
- Automation conditions now use trigger-specific field choices in the editor. A matching database validator migration and regression assertion were added to the branch; these are source changes only and have not been applied to Production.

### Explicitly excluded from this execution request
- Google Gemini API secret configuration.
- Backup destination, backup jobs, or restore drills.
- User-role, permission-matrix, RLS, or authorization changes.

### Remaining work within the requested scope
- Complete CI checks for the current PR head and inspect any failures before accepting the branch.
- Finish source-level functional review of remaining business workflows and add focused regression coverage where a safe, deterministic test is possible.
- Review Android/Web/Windows artifact quality. Public Android signing remains blocked until the owner supplies a keystore through secure repository secrets; never commit signing material.
- Browser/device visual acceptance remains blocked until a safe preview or target-device session is available.
- Cross-module offline support and background synchronization remain incomplete and must not be represented as delivered.
- No Production deployment, PR merge, or Vercel promotion is included in this work.
