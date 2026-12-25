# CODEX Phase 1 — Feature and Schema Gap Analysis

**Date:** 2026-12-15  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Base branch:** `main`  
**Review branch:** `audit/migration-reconciliation-2026-12-15`  
**Supabase project:** `CODEX SYSTEM` (`oogqvkespiaevnmuvozb`)

## Scope

Read-only comparison of the approved feature scope against the current Flutter code and live Supabase schema. No application code, database schema, data, permissions, settings, or Production deployment was changed.

The six functional areas below are reviewed alongside Backup & Recovery. Leave Management is explicitly excluded.

## Current live database facts

- 70 public tables were previously inventoried; RLS is enabled on all 70.
- Relevant sampled row counts at audit time:
  - `employee_attendance`: 1
  - `projects`, `tasks`, `project_phases`: 0 each
  - `project_financials`, `client_invoices`, `client_payments`, `operational_expenses`: 0 each
  - `knowledge_articles`, `knowledge_article_revisions`: 0 each
  - `ai_action_logs`, `employee_target_updates`: 0 each
- Therefore, schema/code presence is confirmed for several features, but end-to-end business behavior cannot be proven from current live records alone.

## Feature status

| Feature | Status | Existing implementation | Main gap / required next work |
|---|---|---|---|
| Backup & Recovery | Missing / high risk | Git source and migration history exist; private Storage buckets exist | Free plan has no included daily backups or PITR. Add external database and Storage backups, secure config escrow, and isolated restore drills |
| Attendance | Database foundation implemented; Flutter integration partial | Existing attendance page plus live `attendance_shifts`, `attendance_shift_assignments`, and `attendance_schedule_days`; RLS and assignment-overlap guard; server-derived Cairo schedule snapshots | Flutter shift UI, lateness/net-hours calculation, break rules, report filters, absence finalization and tests on a disposable environmentn, or complete worked-hours/shift reporting model identified |
| Gantt & Project Timeline | Partial | `projects.start_date/due_date`; `project_phases.start_date/due_date/status/sort_order`; tasks and due dates | Task schema has `due_at` but no task `start_at`; no dependency relation or milestone/baseline model; no Gantt timeline UI identified |
| Project Budgets & Profitability | Partial | `project_financials` with contract, estimated and actual costs; client invoices/payments; operational expenses; finance summary RPC | Need a reconciled project ledger tying invoices, collected payments and project-attributable costs without double-counting. Budget revisions and cost breakdowns need review. Existing finance screen reads payments/expenses; project financials is included in export |
| Company Knowledge Base | Existing / partial | Article CRUD, categories, type, tags, visibility, draft/published state, review date, version and revision history; search/filter in UI | No live article data to validate. Search currently loads a limited set (300) and filters client-side. Dedicated article attachments and review/approval lifecycle need confirmation |
| Approval & Workflow Engine | Partial | Feature-specific approval fields in `ai_action_logs`; reviewed status in `employee_target_updates` | No generic workflow definitions, configurable steps, requests, assignment/delegation, centralized action history or SLA engine found in schema |
| Employee Mobile Workspace | Partial | Existing Flutter app, Android build workflow, shared auth/permissions; employee-accessible task, attendance and target modules | No distinct employee-first workspace/navigation identified. Prefer an employee mode within the existing app and shared Supabase identity/RLS rather than a duplicate backend |

## Detailed evidence and notes

### 1. Attendance

The current page reads `employee_attendance` fields:
- `employee_uid`
- `work_date`
- `check_in_at`
- `check_out_at`
- `status`
- `notes`

The page provides current-user check-in/out context, team attendance listing, and Excel export gated by existing permissions. The schema also has `source`, `created_by_uid`, and timestamps.

Not identified:
- A shift/schedule table.
- Planned start/end times or grace periods.
- Shift assignment history.
- A canonical worked-duration field or rules for breaks/overnight shifts.
- Lateness and absence calculations based on an assigned shift.

Recommendation: extend the existing attendance model only after defining shift rules, timezone, overnight shifts, holidays/weekends, corrections, and audit history. Do not create a separate attendance system.

### 2. Gantt and project timeline

The project page already supports project start and due dates. Project phases include start/due dates and ordered phases. The task model currently includes status, priority, assignee, project/client links, due timestamp, estimated minutes, and actual minutes.

Not identified:
- Task start date.
- Task-to-task dependency records.
- Milestones.
- Baseline/snapshot dates for planned-vs-actual schedule.
- Gantt chart UI.

Recommendation: extend tasks and add dependency/milestone structures only after agreeing on dependency types, cycle prevention, critical path expectations, and project-level date semantics.

### 3. Project budgets and profitability

The live schema contains:
- `project_financials`: `contract_amount`, `estimated_cost`, `actual_cost`, currency, payment terms, notes.
- `client_invoices`: invoice totals, paid amount, dates, status, client/project/contract references.
- `client_payments`: amount, currency, type, status, paid date, invoice/project/client references.
- `operational_expenses`: amount, currency, category, expense date and creator.

The finance UI loads client payments and operational expenses and calls `codex_finance_dashboard_totals`. The export includes project financials, but the audited panel does not establish a complete cost-allocation ledger.

Before adding fields or reports, reconcile:
- Contracted revenue vs invoiced revenue vs collected cash.
- Whether `actual_cost` duplicates operational expenses.
- How shared overhead is allocated.
- Multi-currency conversion and reporting currency.
- Budget changes, approvals, and immutable financial history.

### 4. Company Knowledge Base

The page supports article search/filter and article creation/editing. The schema stores category, article type, tags, visibility, status, publication date, version, related entity and review due date. A separate revision table stores prior versions.

The live article and revision tables were empty at audit time, so revision triggers and actual article lifecycle should be tested with disposable data before relying on them. A dedicated article attachment relation/bucket was not identified in the reviewed schema.

### 5. Approval and workflow engine

The schema has a specific `ai_action_logs.approval_status` lifecycle with requester, reviewer, reviewed timestamp, execution timestamp, and result. Employee target updates also have review fields.

No generic tables matching workflow definitions, workflow steps, workflow requests, or centralized approval actions were found. Feature-specific approvals should not be mistaken for a reusable workflow engine.

Recommendation: design one generic engine with typed business references, versioned workflow definitions, step assignments, decisions, delegation, audit history, permission checks, and idempotent execution. Keep feature-specific approval data compatible through adapters rather than duplicating approval logic.

### 6. Employee Mobile Workspace

The repository already has a Flutter application and Android build workflow. The current employee-related features include attendance, tasks, targets, and permissions.

Recommendation: create a dedicated employee-first mode inside the existing Flutter app with role-aware navigation, employee home, personal tasks, check-in/out, target updates, notifications, and offline-safe queued actions. Reuse the existing Supabase Auth and RLS model. Do not create a second user directory or parallel backend.

### 7. Backup & Recovery

See `docs/BACKUP_RECOVERY_AUDIT.md`. Current organization plan is Free. No verified scheduled database backup, PITR, external Storage copy, configuration escrow, or restore drill was found.

## Cross-cutting implementation constraints

- Preserve current role and per-user permission model.
- Keep RLS enabled and test each feature with Owner, Admin, and Member plus per-user overrides.
- Preserve Arabic/English and RTL/LTR.
- Avoid duplicate tables/modules where a partial implementation already exists.
- Do not modify Social code/data/config under this scope.
- Do not apply migrations to Production during implementation review.
- Use isolated test data and a disposable database for migration and restore validation.
- Leave Management is not part of the scope.

## Suggested implementation order after approval

1. Backup & Recovery foundation — before schema expansion.
2. Attendance shifts and hours — builds on existing attendance.
3. Project timeline/Gantt — extends projects/tasks/phases.
4. Finance reconciliation and project profitability — clarify accounting definitions before schema changes.
5. Generic approval/workflow engine — shared infrastructure for later approvals.
6. Knowledge Base improvements — search, attachments and review lifecycle.
7. Employee mobile workspace — consume the approved attendance, task, workflow and knowledge APIs.

This order is a proposal, not implementation authorization.

## Approval gate

This document records findings only. No code or database implementation should begin until the user approves the feature gap list, data model decisions, and any costs. Production migrations and deployment require separate explicit approval.


## Review follow-up — attendance self-check-in hardening

A follow-up read-only review of the live `employee_attendance` RLS policies, constraints and triggers found that employee self-updates were already protected by `guard_employee_attendance_self_update()` (one check-out only, near server time). However, the self-insert path lacked equivalent server-side validation, so a client could attempt to submit a backdated/future check-in, forged status, manager notes, or an already-populated check-out for its own employee row.

A corrective migration and regression test were added to the review branch:
- `supabase/migrations/20261215150000_guard_self_attendance_checkin.sql`
- `supabase/tests/attendance_self_checkin_guard.sql`

The migration preserves the existing manager correction/import path and validates self-service inserts against the active account, mapped employee identity, current Africa/Cairo work date, server-time tolerance, and fixed self-service fields. This is source-only and has not been executed against Supabase. Runtime verification remains pending in a non-Production test environment.


## Attendance implementation progress — monthly visibility

The existing attendance screen previously showed only the latest 60 rows, with a warning that its daily counts were not complete. A month-level query and manager-facing summary have now been added to the Flutter attendance page.

- The current-month query remains subject to the existing Supabase RLS policies.
- The summary reports visible attendance rows, recorded late statuses, explicitly recorded absences, and the elapsed time between completed check-in/check-out pairs.
- The UI explicitly clarifies that unrecorded absences are not inferred and that elapsed time does not subtract breaks.
- The existing 60-row activity list and self check-in/check-out flow remain in place.

Source: `lib/features/attendance/presentation/attendance_page.dart`.

Still outstanding for the Attendance feature:
- Shift definitions and employee-to-shift assignments.
- Effective dates and weekly working-day configuration.
- Grace period and server-side lateness calculation.
- Break configuration and net worked-hours calculation.
- Reliable absence generation/reconciliation without treating missing records as confirmed absences.
- Period filters and downloadable attendance-only reports.
- Non-Production runtime tests for RLS and all self/manager flows.

No leave-management features are included. No database schema or Production data has been changed as part of this UI update.


## Gantt implementation progress — existing-data timeline preview

A first read-only timeline view has been added inside the existing Project Workspace. It uses only data already present in the live schema:
- Project start and due dates.
- Phase start and due dates, ordered by `sort_order`.
- Task due dates shown as due-date markers/list entries.

The query for project phases is enabled only when the client permission model grants `phases.view` or `phases.manage`; Supabase RLS remains authoritative. The timeline explicitly tells users that tasks are currently shown by due date only because task start dates are not stored.

Source: `lib/features/projects/presentation/projects_page.dart`.

This is a timeline preview, not yet the full Gantt feature. Remaining requirements:
- Task `start_at` / `end_at` or an agreed date-only equivalent.
- Dependency table with same-project validation, cycle prevention and dependency types.
- Milestones with completion state.
- Baseline snapshots for planned-versus-actual comparison.
- Drag/resize editing with permission checks and conflict handling.
- Date-range zoom (week/month/quarter), today marker, overdue/critical path indicators.
- Server-side validation and regression tests for dependency cycles and date consistency.

No schema changes or Production data updates were made for this preview. A full Gantt migration must be created with the Supabase CLI in a proper repository workspace, then tested against a disposable database before it is considered ready.


## Finance follow-up — collection KPI scope and project-cost linkage

A read-only review of the live finance schema and Flutter invoice page found two concrete reporting limitations:

1. Invoice KPI totals were calculated over every loaded invoice, including drafts and cancelled invoices. Those are not issued receivables and should not inflate issued invoice value or outstanding collections. The invoice page now calculates its collection KPIs from `sent`, `partially_paid`, `paid`, and `overdue` invoices only. Draft and cancelled invoices remain visible in the register and filters. The labels and explanatory note now state the KPI scope.
2. `operational_expenses` has no `project_id` column or equivalent project-cost allocation relation in the inspected live schema. Therefore, company expenses cannot currently be reliably attributed to individual projects from that table. `project_financials.actual_cost` is a single project-level number, but the audited schema does not establish whether it duplicates expenses or how it is derived.

The live invoice table was empty during this check, so there were no existing invoice rows to reconcile or demonstrate the KPI difference against.

Source correction: `lib/features/invoices/presentation/client_invoices_page.dart`.

Before implementing project profitability, define a cost ledger that supports direct project expenses, shared overhead allocation, multi-currency conversion, immutable source references, and reconciliation with `project_financials.actual_cost`. Do not simply add `project_id` to expenses and sum both sources; that risks double-counting.


## Workflow engine design follow-up

A reusable workflow architecture proposal has been added at `docs/WORKFLOW_ENGINE_DESIGN.md`.

The proposal preserves the existing feature-specific approval flows in `ai_action_logs` and `employee_target_updates`, and defines a staged path toward versioned workflow definitions, typed business references, reviewer assignments, append-only decisions, idempotent execution adapters, and centralized queues.

This is design-only. No workflow tables, permission keys, RPCs, RLS policies, notifications, legacy-data migration or application UI have been created. The permission catalog and exact tenant-scoping conventions must be re-inventoried before schema work. Product decisions about self-approval, reviewer resolution, delegation, SLA/escalation and the first module adapter remain open.

The first implementation should use a low-risk approval-only request type in a disposable database, then add module adapters individually. Existing AI and employee-target review paths must not be bypassed or silently replaced.


## Attendance timezone consistency review

A source-level follow-up confirmed that the self-check-in trigger validates `work_date` using the database's `Africa/Cairo` date, while the Flutter attendance page currently derives today's date and the monthly query boundaries using the device's local `DateTime.now()`. This is correct when the device timezone is set to Egypt, but can disagree when an employee travels or the device timezone is misconfigured. In that case, the UI may look up a different day or submit a date rejected by the server trigger.

This mismatch is confirmed by source inspection; it has not been changed in this review. A safe correction should use one canonical server-provided Cairo business date/month boundary for both lookup and submission, rather than hardcoding UTC+2 (which would break during Egypt daylight-saving time). The app currently has no timezone package dependency, and adding a client-side DST implementation without a verified test suite would be less reliable than a server-backed date source.

No production behavior or database code was changed for this finding.


## Knowledge Base follow-up — source fix and live read-only checks

### Application fix on this branch

The Knowledge Base loader previously used a single `.limit(300)` query, while search and status filtering were performed only over the returned in-memory list. This silently hid any article beyond the newest 300 rows. The loader now retrieves bounded 300-row pages with `.range(offset, offset + pageSize - 1)`, ordered by `updated_at DESC, id ASC` for deterministic ordering when timestamps tie. Search/filter behavior and existing RLS are unchanged.

### Live read-only findings

- `knowledge_articles` and `knowledge_article_revisions` currently each contain 0 rows in the live project, so there is no existing content to migrate or reconcile.
- The article SELECT policy requires an active CODEX account and allows published team-visible articles to users with `knowledge.view`, authors to read their own articles, and users with `knowledge.manage` to manage/read all articles. Draft visibility therefore remains constrained by RLS, not by the UI filter.
- Revision SELECT is scoped through the parent article and the same published-team / author / manager access model.
- A database trigger snapshots prior content into `knowledge_article_revisions` when content-bearing fields change, and increments the article version. Status-only changes do not create a content revision, which is appropriate for the current content-history model.
- Current Storage buckets are `codex-chat-files`, `codex-private`, `codex-task-files`, and `owner-weekly-reports`; there is no dedicated Knowledge Base attachment bucket. The current article/revision schema also has no attachment relation/metadata column.

### Remaining gaps

- Dedicated private article attachments, with explicit owner/article permissions, metadata, size/type limits, signed download URLs and deletion lifecycle.
- Search scalability: the current UI still loads all RLS-visible article content into memory and filters locally. For a large knowledge base, introduce server-side search (with safe query semantics and appropriate indexes) rather than downloading every full article body.
- Review workflow: review-due dates are stored/displayed, but there is no automated review queue, reviewer assignment, reminders, or stale-content escalation.
- Category management is still free-text; a controlled category model and localized labels may be needed as the library grows.
- Add automated tests for pagination beyond 300 rows, equal updated_at timestamps, permission-scoped drafts, revision snapshots and failed page requests.

The live SQL checks above were read-only. No article rows, policies, Storage buckets, triggers or database schema were modified. The Flutter pagination fix is committed to the review branch but has not been compiled or exercised against a seeded dataset.


## Employee Mobile Workspace follow-up

A mobile-first employee workspace architecture proposal is now documented in `docs/EMPLOYEE_WORKSPACE_DESIGN.md`.

The audit confirms that the existing Flutter app already has tasks, attendance, targets, knowledge, notifications, chat and profile routes, with an existing general dashboard and role-aware navigation. The recommended direction is a focused employee home inside the same Flutter app, reusing the current Auth, providers, permissions and RLS rather than creating a second app or employee identity model.

The design explicitly keeps attendance online until server-validated Cairo time is available, treats pending target updates as pending (not approved actual progress), scopes Member queries to the active employee, and separates safe cached reads from actions that require server authorization. This is design-only; no routes, UI, cache, permissions, database objects or Production settings were changed.

## Attendance shift design — implementation gate

A dedicated design document now defines the shift-scheduling and attendance-reconciliation contract: `docs/ATTENDANCE_SHIFT_DESIGN.md`.

It specifies shift definitions, effective employee assignments, immutable daily schedule snapshots, Cairo/IANA timezone handling, grace-period boundaries, unpaid-break overlap calculations, pending versus finalized absence, permission boundaries, reporting, SQL test coverage and staged rollout.

This is intentionally design-only. The live schema's exact tenant key, identity relation, permission conventions and existing constraints must be re-inventoried before migration authoring. Product rules for overnight shifts, multiple daily sessions, absence finalization buffer and break handling also need to be settled. No Leave Management feature is included.

No SQL migration, table, RPC, policy, trigger, permission, Flutter screen, Supabase setting or Production data was changed for this design.


## Follow-up execution — 2026-12-15

After the original read-only audit, the user explicitly authorized applying the pending SQL files and creating the attendance shift tables. Three migrations were applied and verified in the live Supabase project: invoice payment integrity, self-check-in guard, and attendance shift schema. Regression SQL for invoice payment, self-check-in and shift schema passed in rollback transactions. Synthetic fixtures were confirmed absent afterward. The original audit facts above remain historical baseline, not current state.

The live database now has shift definitions, effective assignments and daily schedule snapshots. This is a database foundation only: the Flutter UI is not yet wired to manage shifts or display the snapshots; lateness/net worked hours, break handling, absence finalization and report UX remain incomplete. No Leave Management, Social, Storage or Vercel Production changes were made.

## Current-state superseding addendum — 2026-12-25

The historical review above predates several completed implementations and must not be treated as the current release inventory. The following later source/Production checks supersede earlier statements where they conflict:

- **Database reconciliation:** 259/259 branch migration SQL files match 259/259 Production migration ledger entries by exact version and name. 89/89 public tables have RLS enabled; no public base table was found without RLS.
- **Attendance:** shift definitions, effective-dated assignments, Cairo schedule generation, lateness/worked-minute snapshots, absence-pending/finalization controls, and monthly attendance approval/review structures are now present. The Flutter shifts page exposes schedule, shift, and assignment tabs. Real device-based clock-in/out, employee/manager workflow acceptance, and report/period validation remain open. No Leave Management is included.
- **Gantt/project timeline:** task start dates, dependency rows, four dependency types, lag, cycle prevention, atomic dependency updates, and a read-only dependency-aware timeline view now exist. The timeline is not a full drag/drop Gantt editor; baseline comparison and critical-path behavior remain open. Task dates and dependency edits are available through the task workflows rather than direct timeline drag interactions.
- **Knowledge Base:** paginated retrieval and revision history exist. Private article attachments now have a dedicated RLS-protected metadata table and private Storage bucket, with upload, short-lived signed-link access, and manager deletion in the Flutter UI. Binary upload/download acceptance and a complete review/approval lifecycle remain open.
- **AI Agent:** the runtime supports department-scoped tools, finalized plan snapshots, approval/rejection, separate execution, cancellation, tool traces, and stale-run recovery that stops stale work without automatic replay. End-to-end authorized acceptance, provider cost accuracy, and operational retry/recovery acceptance remain open.
- **Social:** OAuth/account sync and scheduled metric synchronization exist. The content planner still does not dispatch scheduled content to provider APIs. The UI now requires an HTTP(S) external post URL before recording a post as published, so the local status is backed by a reference; this is not automatic publishing.
- **Project profitability:** invoice/collection summaries exist, but a reconciled project cost-allocation ledger and clear treatment of shared overhead/actual-cost duplication remain open.
- **Backup & Recovery:** still not implemented. There is no approved external destination, credentials, complete DB + private Storage backup, or restore drill. Do not copy customer data or private files to GitHub.
- **Offline:** the encrypted task snapshot/outbox is limited to Tasks. Other modules have no offline cache and there is no OS-level background worker.

Production migration and security checks were run without creating test business records. The current release blocker register and remaining-feature tracker are the authoritative closeout documents.


Knowledge attachment follow-up: the metadata table has no client UPDATE grant. Production migration `20261225175715_revoke_knowledge_attachment_update_privilege` explicitly revokes all grants then restores only SELECT/INSERT/DELETE for authenticated. Catalog verification confirms anon has no table privileges and authenticated cannot update attachment metadata.
