# CODEX Completion Roadmap — Two Phases

**Working branch:** `codex/phase1-core-redesign-ai-foundation`  
**Baseline:** `phase67/employee-hr-completion`

This is the active completion plan. It replaces the former three-stage roadmap. It is an implementation plan, not a claim that every item is complete.

## Permanent scope decisions

- The product remains Flutter + Supabase for this completion cycle. No Tauri migration is included.
- Keep CODEX identity, current visual direction, working business data, and existing routes. Redesign incrementally; do not randomly replace the product identity.
- Existing social pages and connected-account state remain untouched. No new social linking, OAuth, provider sync, or social redesign.
- No employee leave/holiday module.
- **Electronic signatures are permanently out of scope.** Do not build signing UI, signature-provider integrations, signing URLs, provider webhooks, or signature approval flows. Contracts remain ordinary business records with document upload, download, version history, and audit history. Existing empty signature tables/permissions are legacy database artifacts and must be cleaned up through a reviewed migration before they can be considered fully removed from the schema.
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
2. Add document versioning/replacement history, uploader identity, timestamps, and download audit.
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
- Contract documents have version and audit history; there is no signing feature.
- Core screens pass the agreed visual review matrix.
- Known security and backup gaps are documented and resolved or explicitly accepted.

## Phase 2 — AI operations, intelligence, and final readiness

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
- The latest recorded migration inventory was 154 local migration files aligned with 154 Production ledger entries. Recheck before any future migration work.
- Flutter tests, analyzer, and builds have not been run in this work session. No Production migration, merge to `main`, or Vercel deployment was performed.

## Working discipline

For every module: **Inventory → implement evidenced gaps → review → acceptance**.  
For every schema change: prepare and review a migration on the development branch; Production application requires separate explicit approval.  
For every release: Preview validation and Production rollout are separate decisions.  
Do not claim completion without recorded evidence.
