# CODEX Completion Roadmap — Two Phases

**Working branch:** `codex/phase1-core-redesign-ai-foundation`  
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
5. Record offline/sync as a separate architecture gap; the current application remains online-only.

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

**Status: IN PROGRESS.** The Phase 2 runtime implementation contract is at `docs/CODEX_PHASE2_AI_RUNTIME_IMPLEMENTATION.md`. A code-owned tool allowlist, server-side Edge Function source for registry/plan/execute/cancel, and Flutter Agent console integration for configuration, runs, approvals, execution, and cancellation have been added. Production currently has zero configured Agents or Agent tools. `codex-ai-agent-runtime` is deployed and active at version 1, but that deployed version is older than the current branch source and does not include the branch's lease heartbeat/renewal and CORS-origin hardening. No Edge Function deployment or secret change was made in this completion work.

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

## Current implementation notes — 19 December 2026

- The branch has department-aware Employee workspaces for Sales, Marketing, and Media. The existing department permission matrix is loaded into the access policy, and navigation shortcuts remain permission-gated.
- The task repository now performs a client-side prerequisite check before moving a task to in-progress or done, covering all four dependency types and lag. The dependency editor preserves each predecessor's own type and lag, and task details show prerequisite status.
- **Server-side task dependency enforcement is still outstanding.** Do not treat the Flutter check as sufficient protection against direct API calls or concurrent updates.
- Electronic-signature UI and signature permissions were removed from the application code. Production still contains empty legacy `contract_signatures` and `contract_signature_events` tables and related permission rows; a reviewed cleanup migration is still required to remove those schema artifacts.
- Existing atomic sales quote/invoice workflows and payment receipt/reversal foundations are present, but full role-by-role and end-to-end acceptance remains outstanding.
- Verified on 2026-12-25: 246 source migration files match 246 Production ledger entries by exact version; the migration history is aligned. Recheck both sides before every future schema change.
- Flutter tests, analyzer, and builds have not been run in this work session. No Production migration, merge to `main`, or Vercel deployment was performed.

### Follow-up acceptance audit — 19 December 2026

- A read-only Production catalog inspection found no task-status trigger or RPC that checks predecessor completion/start conditions before a task status update. The existing task update trigger protects assignment/creator/client ownership fields only. The dependency-set RPC validates and atomically replaces dependency edges; it does not enforce status transitions. Server-side dependency enforcement remains a release-blocking Phase 1 item.
- The Production payment reversal RPC definitions were inspected read-only. Reversal requests serialize on a payment advisory lock, reserve pending and completed amounts, and reject requests exceeding the original payment amount. Review is restricted to Finance managers and only pending reversals can be reviewed; invoice balance changes occur in the same transaction as approval. The UI now calls this an **internal payment-ledger reversal**, explicitly stating that approval does not issue an external bank/payment-gateway refund.
- Production contract documents now include version groups, version numbers, previous-version links, and a current-version marker. A database trigger enforces same-contract sequential versions and immutable version identity; document history cannot be hard-deleted when a successor exists. The Flutter UI uploads new versions and logs `signed_url_issued` to `audit_logs` before opening the signed URL. This records link issuance, not proof that the recipient downloaded the file.
- Electronic-signature UI and Dart permissions are absent, but legacy signature tables and related database permission rows remain in Production. Their reviewed schema cleanup is still outstanding.
- The latest route inventory has not been accepted screen-by-screen across all 33 routes. Role-by-role action acceptance and a verified backup/restore drill also remain outstanding.
- A fresh Production Supabase Issues read reports 19 authenticated-callable `SECURITY DEFINER` function findings, Leaked Password Protection disabled, and 3 multiple-permissive-SELECT-policy performance findings (all on attendance tables). The health check currently reports no findings. These are review/remediation items, not proof that each function is exploitable; each function needs an authorization-purpose review before changing its execution grants or security mode.
- No tests, analyzer, build, Production schema change, merge, or deployment was performed during this follow-up.

**Phase 1 status: NOT COMPLETE.** The remaining blockers are role-by-role and route-by-route acceptance, legacy signature-schema cleanup review, visual/permission acceptance, and security/backup evidence. Contract document version lineage and signed-URL issuance auditing are now present in Production; actual download completion is not independently verified.

### Current implementation notes — 25 December 2026

- Production Supabase has 88 public tables, and all 88 have RLS enabled.
- The 246 SQL migration files in the branch match all 246 Production migration-ledger versions. The latest applied migration normalizes legacy Owner/Admin department values; the preceding migration adds server-authored self-service attendance timestamps.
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
- Sales quotation UI currently captures one line item per quotation. The database atomic quote/invoice workflow supports multiple line items, but the current dialog does not expose them. This is a product-completeness item for the sales workflow.
- Production data is empty for the sales-to-cash entities listed above, so runtime end-to-end acceptance cannot be evidenced from real records. No synthetic production transactions were created; use the final approved verification plan without a test environment.
- Current Supabase issue scan (2026-12-25): no warning-level Performance or Health findings; Security reports leaked-password protection disabled and 34 authenticated-callable `SECURITY DEFINER` functions. Catalog review confirms all 34 have an empty `search_path`, none are executable by `anon`, and each contains an account/role/permission or self-ownership guard. This explains the linter warning but does not replace function-by-function authorization review. Leaked-password protection remains a configuration item and was not changed.
- Finance reporting currently reads the canonical `client_payments` ledger only; Production currently has no payment rows, so double-counting behavior cannot be validated against live payment examples.
- PR #38 remains open and draft. No merge, Vercel build/deployment, or Edge Function deployment was performed.
- Flutter analyzer, tests, and platform builds remain intentionally deferred until the final verification pass.

**Phase 1 remains INCOMPLETE.** The remaining work includes role-by-role acceptance, complete backup/restore evidence, and final security/UX acceptance. Contract version lineage and signed-URL issuance audit are implemented; actual download completion is not independently verified. Legacy signature schema cleanup is complete.

## Working discipline

For every module: **Inventory → implement evidenced gaps → review → acceptance**.  
For every schema change: prepare and review a migration on the active branch, then apply it to Production only within the Owner's explicit migration authorization for this completion cycle. This does not authorize Edge Function deployments, application deployments, or PR merges.  
For every release: Preview validation and Production rollout are separate decisions.  
Do not claim completion without recorded evidence.
