# CODEX SYSTEM — Phase 01 Master Audit

**Audit date:** 2026-12-05  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Production branch:** `main`  
**Audit scope:** Read-only inspection of GitHub source, CI, Vercel deployment metadata, and the configured Supabase project.  
**Safety:** No changes were made to `main`, Production, Supabase schema/data, Auth, RLS, secrets, or Vercel project settings.

## Executive result

The repository is a Flutter application using Riverpod, GoRouter, and Supabase. It has a working foundation for private username/password authentication and role-aware navigation, but several business modules still use demo repositories. The current source does not yet satisfy the approved Web + Windows + Android release scope.

**Release decision: NOT READY.** The feature branch CI currently fails during `flutter analyze`; tests are skipped. The Vercel preview associated with the branch is blocked by team/commit-author permissions before a usable preview is produced.

## 1. Repository and change control

- `main` was at `40d3d5b7754dd7b37c564aa234788d22799070a5` during comparison.
- `codex/dark-theme-polish` was 13 commits ahead and 0 behind `main`.
- PR #1 (`Polish CODEX theme and persist user preferences`) is open and Draft; it is not merged.
- PR #1 changes eight files: theme, app startup, settings, home, dependency manifest, tests, and Flutter CI workflow.
- A separate working branch, `codex/phase-01-audit-and-phase-02-architecture`, was created from commit `54be55acebd097f245c34b576d6e400c05aff1bc`. It does not modify `main`.

## 2. Current application structure

### Existing routes/screens

- Login
- Home
- Clients list, create/edit, and details
- CRM activity timeline
- Tasks
- Notifications
- Reports
- Settings
- Profile
- User management

The shared app shell exposes Home, Clients, CRM, Tasks, and a More sheet for Notifications, Reports, Profile, User Management, and Settings.

### Existing foundations

- Flutter application.
- Riverpod state management.
- GoRouter navigation and signed-in route redirect.
- Supabase Flutter client initialization.
- Username/password login mapped to the reserved `@codex.invalid` identity namespace.
- Owner / Admin / Member role vocabulary and permission override model.
- Client-side access policy used for navigation; database RLS is documented as authoritative.
- One deployed Supabase Edge Function: `codex-create-user`.

### Demo-only or incomplete areas

- Clients provider defaults to `DemoClientsRepository`.
- Tasks provider defaults to `DemoTasksRepository`.
- CRM provider defaults to `DemoCrmRepository`.
- Reports aggregate the repositories above, so their current data is not evidence of live business data.
- Settings providers on `main` are in-memory only.
- No Projects screen/route was found in the router, despite Projects tables existing in Supabase.
- No Finance, HR/attendance, Chat/Realtime, AI Agents, or AI Automation screens/routes were found in the current router.
- No confirmed end-to-end offline cache, durable write queue, or synchronization/conflict-resolution implementation was found.

## 3. Platform readiness

| Target | Source evidence | Audit result |
|---|---|---|
| Web | `web/index.html` was not present at the checked path; README says Web scaffolding must be generated. | Not release-ready |
| Windows | `windows/CMakeLists.txt` was not present at the checked path. | Not release-ready |
| Android | Android Gradle project exists. Application ID remains `com.example.codex_system`; release build uses debug signing. | Development scaffold only |

The approved target remains one Flutter codebase for Web, Windows, and Android unless a later architecture decision explicitly changes it.

## 4. Supabase live inventory (read-only)

Project: `CODEX SYSTEM`  
Project ref: `oogqvkespiaevnmuvozb`  
Observed status: `ACTIVE_HEALTHY`  
Database engine: PostgreSQL 17.12

All 21 listed public tables had RLS enabled.

| Table | Rows |
|---|---:|
| app_users | 3 |
| roles | 3 |
| permissions | 26 |
| role_permissions | 78 |
| user_permission_overrides | 0 |
| clients | 0 |
| client_import_batches | 0 |
| client_import_rows | 0 |
| client_assignments | 0 |
| client_activities | 0 |
| projects | 0 |
| project_members | 0 |
| tasks | 0 |
| internal_messages | 0 |
| notifications | 0 |
| kpi_definitions | 0 |
| kpi_entries | 0 |
| data_export_logs | 0 |
| audit_logs | 1 |
| user_preferences | 0 |
| app_settings | 0 |

The database contains foundational identity, permissions, CRM, projects, tasks, messaging, notifications, KPI, export, audit, preference, and settings tables. It does **not** currently expose dedicated Finance ledger/payroll tables or HR employee attendance/leave/shift tables in the inspected public table inventory.

The Supabase migration-history listing returned no recorded migrations, even though the repository README documents five SQL migration files. This must be reconciled before future schema changes; do not blindly reapply migrations to the live project.

One Edge Function, `codex-create-user`, is listed as ACTIVE with JWT verification enabled.

## 5. Supabase advisor findings

These are advisory findings, not proof that every flagged function is exploitable. They require code/policy review before remediation.

### Security

- 13 SECURITY DEFINER functions are executable by the `authenticated` role and were flagged for review. Each function must be checked for authorization checks, intended exposure, and least-privilege grants.
- Leaked password protection is disabled.

### Performance

- 19 foreign keys lack covering indexes.
- 7 indexes are currently reported unused.
- 6 tables have multiple permissive SELECT policies.

No database remediation was performed during this audit.

## 6. CI and deployment status

### GitHub Actions

Workflow run `47543479452` for commit `54be55acebd097f245c34b576d6e400c05aff1bc` completed with failure:

- Dependency installation: passed.
- `flutter analyze`: failed with 50 reported issues.
- `flutter test`: skipped because the Analyze step failed.
- At least one warning is an unused local variable in `lib/features/tasks/presentation/tasks_page.dart:215`; additional infos include deprecated APIs and style/performance lints.

This must be corrected and the full test suite rerun before merge.

### Vercel

Preview deployment `dpl_6ttVhHh4HHEYJXAHHZPr7UUXnFUu` is `BLOCKED`. Vercel reports that the commit author lacks permission to create deployments for the project. This is a deployment permission block, not a successful build and not proof of an application runtime failure.

Production was not changed.

## 7. Phase 01 gap register and priorities

| Priority | Gap | Planned phase |
|---|---|---|
| P0 | Resolve CI analyzer failure and establish a green test baseline | Phase 05 |
| P0 | Reconcile Supabase migration history with repository SQL without reapplying blindly | Phase 06 |
| P0 | Review SECURITY DEFINER RPC grants and RLS policies | Phase 09 |
| P0 | Restore/enable authorized Vercel preview deployments | Phase 05 / 20 |
| P1 | Replace demo Clients, Tasks, and CRM repositories with secured backend repositories | Phases 11–12 |
| P1 | Implement real Projects UI and repository | Implemented in backend integration pass; authenticated CRUD validation remains outstanding |
| P1 | Add Finance schema and workflows | Phase 13 |
| P1 | Add HR, shifts, attendance, leave, and correction audit trail | Phase 14 |
| P1 | Implement real-time messaging and notifications | Phase 16 |
| P1 | Build AI agent execution, tools, memory, approvals, and auditability | Phases 17–18 |
| P1 | Implement offline persistence, queued writes, sync, and conflict handling | Phase 02 / 06 / module phases |
| P1 | Generate and validate Web and Windows platform scaffolding; replace Android placeholder ID and debug signing | Phases 02–03 / 20 |
| P2 | Review missing foreign-key indexes, duplicate permissive policies, and unused indexes | Phase 09 / 19 |
| P2 | Enable leaked-password protection after checking the intended Auth policy | Phase 09 |

## 8. Phase 01 acceptance

Phase 01 is accepted as a **source and service inventory**, not as a production QA sign-off. It identifies the current implementation, gaps, and blockers. No writes were made to Supabase or Production.

## 9. Phase 02 architecture baseline

The architecture baseline is documented separately in `docs/roadmap/PHASE_02_ARCHITECTURE.md`. Key constraints:

- Keep Flutter as the shared client for Web, Windows, and Android.
- Keep Supabase as the only backend/auth provider.
- Preserve the current single-company model; do not introduce multi-tenancy without a new explicit product decision.
- Keep Owner / Admin / Member with Owner-controlled per-user permission overrides.
- PostgreSQL RLS remains the source of authorization truth.
- Design offline storage and synchronization as a first-class capability; do not claim offline support until conflict and retry behavior are tested.

## 10. No-demo integrity pass (December 2026)

The frontend previously had in-memory fallback repositories for Clients, CRM activities, and Tasks. These were removed from the active feature branch. The providers now fail closed until persistent Supabase repositories are implemented; the UI displays explicit unavailable states instead of presenting temporary records as saved business data. Temporary task/CRM creation controls were disabled, and in-memory settings controls were removed/disabled. Home KPI cards remain unavailable placeholders and do not display fabricated counts.

This is an intentional safety state, not a claim that those modules are complete. The next implementation work is to build and verify real Supabase repositories against the reconciled schema, add RLS-backed authorization, and only then re-enable create/update/delete actions. Existing Flutter tests remain quality checks and are not production/demo business data.

**Verification limitation:** source changes were committed to the feature branch, but Flutter analyze/tests have not been executed in a local Flutter environment during this pass. No Supabase schema/data or Production deployment was changed.


## 11. Follow-up no-demo audit (2026-12-08)

Reviewed the active feature-branch sources for authentication readiness, home dashboard placeholders, notifications, and the checked Supabase SQL/bootstrap files.

- Supabase readiness now requires an initialized client, not merely non-empty compile-time configuration. If initialization fails, the login action remains disabled and the screen reports that the connection could not be initialized instead of presenting the failure as incorrect credentials.
- The home task shortcut now describes viewing assigned tasks; it no longer claims that a new follow-up can be created while task creation is disabled.
- Notifications no longer expose a local-only “mark as read” action. Read state must be backed by persistent notification storage before such an action is reintroduced.
- The checked initial SQL migration inserts only system role/permission catalog entries. The Owner bootstrap SQL contains an explicit placeholder UID and is a trusted setup template, not a seeded business user. No sample clients, tasks, CRM activities, projects, or notification records were found in the inspected portions.
- This is a targeted source review, not proof that every file in the repository is free of demo/sample data. A full repository-wide scan and Flutter validation remain outstanding.

The feature branch currently compares as 47 commits ahead and 0 behind the recorded main base SHA. The latest Vercel status check is pending. No PR was created, no merge or production deployment was performed, and no Supabase data/schema was changed.


## 12. Supabase repository integration pass (2026-12-08)

Implemented on the feature branch, without changing the live database schema or records:

- Added Supabase-backed repository implementations for `clients`, `client_activities` (CRM), and `tasks`.
- Connected the three Riverpod repository providers to the initialized Supabase client. There is no in-memory or demo fallback.
- Implemented reads and create/update/delete operations using the existing table/column names. Existing rows are updated separately from inserts so the client does not rely on an UPSERT path that could bypass the intended insert/update policy distinction.
- Client deletion is an archive update (`is_archived = true`) rather than a destructive delete.
- Task and CRM display names are resolved from the existing clients table; user-scoped RLS remains enforced by PostgreSQL.
- Restored the Clients create action only when the loaded access policy grants `clients.manage`; refreshed the list from Supabase after actions.
- Removed the stale deleted-settings-provider import from app startup and retained explicit fixed defaults while settings persistence is not implemented.
- Updated connection/error copy so it no longer claims these modules are still waiting for initial database wiring.

### Live database checks (read-only)

- Project `oogqvkespiaevnmuvozb` reports `ACTIVE_HEALTHY` on PostgreSQL 17.12.
- Existing `clients`, `client_activities`, and `tasks` tables and expected columns were confirmed; RLS is enabled on all three.
- Existing policies were inspected: client creation requires `clients.manage`; CRM insert/update require the corresponding CRM permissions and assigned-client scope; task inserts/updates are scoped to the assigned user or team-management permission.
- Live row counts at inspection time: clients 0, client_activities 0, tasks 0. No records were inserted or modified as part of this pass.
- Supabase migration history still reports no recorded migrations although the schema is present. This was not changed; reconcile history before any future DDL/migration work.

### Verification limits and remaining work

The repository code is now wired to the live Supabase client, but no authenticated app session was available to perform an end-to-end CRUD test under real Owner/Admin/Member accounts. Flutter Analyze and Flutter tests have not been run in this environment. Therefore this is an implementation pass, not a verified production release. The CRM activity creation UI and task creation/assignment UI remain incomplete; their repository contracts now have persistent implementations, but write actions should remain unavailable until the forms and role-specific UX are completed and tested. No Production deploy, PR merge, schema change, or live data write was performed.


## 13. CRM, task, and client form completion pass (2026-12-08)

Implemented on the feature branch:

- Added a CRM activity creation screen with required client selection, activity type, title, description, outcome, priority, and optional follow-up date/time.
- Added a task creation screen with title, instructions, priority, due date/time, optional client link, estimated minutes, and assignee selection for users with team-task management permission.
- Added guarded create actions and routes for CRM and Tasks.
- Task assignee choices are loaded from the existing app_users table only for users whose client-side policy allows team assignment. The existing RLS policies on app_users remain authoritative.
- Added refresh actions to CRM and Tasks screens, improved task save/delete/status error feedback, and persisted completed_at when a task is marked done.
- Expanded client create/edit form with source field and email validation. Existing assigned and creator IDs are preserved when editing a client, preventing accidental clearing of assignment metadata.
- No schema, migration, production configuration, or live business records were changed.

### RLS compatibility observations

- app_users SELECT policy permits self, team-view, or user-management access; manager-only assignee lookup is consistent with the existing team-management UX.
- Task INSERT policy requires creator UID to match the authenticated user and either team-management permission or self-assignment. The task form applies this boundary.
- CRM INSERT policy requires CRM management permission, performer UID to match the authenticated user, and access to the linked client. The CRM form selects from the same scoped client provider.
- Initial inspection did not return project policies. A later live inspection on 2026-12-08 found `projects_select_permission`, `projects_manage_permission`, and matching `project_members` policies; see section 25 for the implementation and remaining authenticated-test requirement.

### Verification status

- These changes were committed to the feature branch.
- The repository has no .github/workflows files, and no GitHub Actions run is available for this branch.
- Flutter Analyze, Flutter tests, and authenticated end-to-end form submission were not run in this environment. The UI and repository wiring therefore remain pending compile/runtime verification.
- No live Supabase rows were inserted or modified.


## 14. Dashboard, projects, and navigation follow-up (2026-12-08)

- Replaced dashboard KPI placeholders with live counts from the Supabase-backed clients, CRM activities, and tasks providers. Loading and error states are explicit and provide a retry action.
- Added a Projects route and navigation entry. At the time, the screen was intentionally unavailable because the initial policy inspection returned no project policies. This was superseded after the later live inspection found the policies; see section 25.
- Added refresh to the task-derived notifications screen.
- Added error feedback for CRM follow-up completion and activity deletion.
- No live records, schema, RLS policies, migrations, or production deployment were changed.

### Remaining UI/backend limitations

- Dashboard task/client/CRM figures are live counts, not a full analytical dashboard or historical trend report.
- Notifications are derived from current task due dates; a persistent notification inbox, read/unread state, push delivery, and notification preferences are not implemented.
- Settings preference controls remain disabled until persistent preference storage and localization/theme switching are implemented.
- Projects remained unavailable at this stage; superseded by the live policy discovery and repository implementation in section 25. Authenticated role testing remains outstanding.
- Flutter Analyze, tests, and authenticated UI/CRUD checks remain unrun; no compile-success claim is made.


## 15. Settings and notification correctness pass (2026-12-08)

- Reworked Settings to display the authenticated account email and actual Supabase client readiness instead of a placeholder username.
- Removed inert language/theme dropdowns and the nonfunctional notification switch. The screen now explains which preference capabilities are not yet backed by persistent storage; no misleading controls are presented.
- Corrected task notification time classification: overdue means due before the current moment, and upcoming means due within the next 24 hours.
- No database schema, RLS, live records, Auth configuration, or production deployment were changed.
- Flutter Analyze, tests, and authenticated runtime checks remain outstanding.


## 16. Client permission enforcement follow-up (2026-12-08)

- Client detail screens now show the edit action only when the loaded access policy grants client management or assigned-client updates for the signed-in user.
- The client form independently checks the same permissions before rendering editable controls. Creating a client requires `clients.manage`; editing requires `clients.manage` or `clients.update_assigned` plus a matching assigned-user ID.
- The edit route no longer treats a missing route payload as a new-client form, preventing an invalid edit URL from falling through into create mode.
- Client deletion remains hidden unless `clients.delete` is granted. The existing repository performs archival rather than a destructive delete.
- These are client-side UX guards only. PostgreSQL RLS remains authoritative; no RLS policy, database schema, live record, Auth setting, or production setting was changed.
- CRM activity deletion is guarded by `crm.delete`; CRM creation and follow-up updates are guarded by the existing CRM management flow. Task list visibility is filtered to assigned tasks unless team-task access is granted; team-wide task controls remain restricted to `tasks.manage_team`.
- Flutter Analyze, Flutter tests, and authenticated Owner/Admin/Member permission tests have not been run. These changes are source-reviewed but not compile/runtime verified.


## 17. CRM and task action-level permission pass (2026-12-08)

- Added independent permission checks inside the task creation and CRM activity creation screens, not only on their navigation buttons.
- Added router guards for direct navigation to `/tasks/new` and `/crm/new`; these require `tasks.manage` and `crm.manage` respectively. The general module routes continue to require their view permissions.
- CRM follow-up completion is now hidden unless `crm.manage` is granted. CRM activity deletion remains gated by `crm.delete`.
- Extended the existing access-policy unit test file to cover member defaults and explicit per-user grants/revocations for task and CRM permissions, plus team-task access.
- Existing task status controls remain available for tasks returned by the user's RLS-scoped query; team-wide assignment/status/delete controls remain limited to team-task managers.
- These checks improve client-side behavior only. Supabase RLS remains the actual security boundary; no database policies or live data were modified.
- Tests were added but not executed. Flutter Analyze, Flutter tests, and authenticated tests against Owner/Admin/Member sessions remain unverified. No build-success claim is made.


## 18. Task status action permission follow-up (2026-12-08)

- Task status checkboxes are now disabled when the loaded policy does not grant `tasks.manage`; direct task creation is independently guarded in the form and router.
- Team-level task menu actions remain available only with `tasks.manage_team`.
- This avoids exposing an interactive status mutation control to a user whose individual override explicitly revokes task management.
- No database/RLS changes or live task writes were performed. The test suite and Flutter analyzer remain unexecuted, so compilation and runtime behavior are not yet verified.


## 19. Additional frontend workspace shells (2026-12-08)

Added responsive, routed frontend workspace entry points for Finance, HR, Internal Chat, and AI & Automation. Each workspace presents its intended capability areas and a clear backend-readiness notice. The screens contain no seeded/sample business records and expose no save, edit, payment, messaging, payroll, AI execution, or automation actions.

- Finance and AI navigation are restricted to the existing `reports.view_all` permission.
- HR and Chat navigation are restricted to the existing `team.view` permission.
- The shared navigation exposes the four new workspaces on mobile and wide layouts.
- Added access-policy tests for member denial and Admin access to these workspaces; tests were added but not executed.
- Finance and HR remain frontend scope shells only: the inspected schema has no dedicated finance ledger/payroll tables or HR attendance/leave/shift tables.
- Chat initially had only an internal-messages table. The repository and manual-refresh messaging UI were added in section 24; Realtime and attachments remain unavailable.
- AI/automation has no verified model integration, tool authorization, approval workflow, or execution audit implementation.
- No Supabase schema, RLS, Auth, live records, Vercel settings, production branch, or deployment was changed.

**Verification limitation:** Flutter Analyze, Flutter tests, browser/mobile visual checks, and authenticated role-based navigation checks were not run. The new screens are implementation scaffolds with explicit unavailable boundaries, not complete operational modules or a Phase 01 acceptance claim.


## 20. CRM sales pipeline frontend (2026-12-08)

- Added a dedicated CRM sales-pipeline board at `/crm/pipeline`, reachable from the CRM activity page.
- The board lays out five stages: New, Qualified, Quotation, Negotiation, and Won. It adapts to narrow screens with horizontal scrolling.
- Each stage explicitly shows an empty/unconnected state. No sample deals, fabricated counts, or write actions are present.
- The route inherits the existing CRM view permission guard.
- Added a widget test covering stage labels and empty-state messaging. Test source was added but not executed.
- This is a frontend-only board. The current inspected schema has no verified sales-deals/pipeline stage data contract, so moving deals, creating opportunities, amounts, forecasting, and win/loss analytics remain unavailable until backend schema/RLS and repository integration are approved and tested.
- No database, Auth, RLS, live records, production branch, or deployment settings were changed.
- Flutter Analyze, Flutter tests, and visual browser/device checks remain unrun.


## 21. Dedicated Finance, HR, Chat, and AI frontend screens (2026-12-08)

Replaced the generic workspace overview routes with dedicated module layouts:

- `/finance`: finance overview, unavailable KPI values, and sections for revenue, expenses, invoices, budgets, and financial reports.
- `/hr`: team directory empty state and sections for employee files, attendance, shifts, leave, and payroll.
- `/chat`: initially rendered an unavailable conversation shell. This was superseded by the Supabase-backed manual-refresh messaging workflow in section 24.
- `/ai`: assistant landing workspace with capability cards for report summaries, performance analysis, follow-up suggestions, and automation. It explicitly states no AI provider or execution tools are connected.
- Added widget test source for all four screens. Tests were not executed.
- No mock financial balances, employees, conversations, messages, AI responses, or automation runs are displayed.
- Finance, HR, and AI remain unavailable because their dedicated backends are absent. Chat now writes through the existing RLS-protected messages table; Realtime and authenticated end-to-end validation remain pending.
- No Supabase schema, RLS, Auth, live data, production branch, or Vercel configuration was changed.
- Flutter Analyze, Flutter tests, and browser/device visual QA remain unrun.


## 22. User-management frontend safety review (2026-12-08)

- Reviewed the user-management screen, repository, access-policy model, and policy tests.
- The screen already limits role choices to Admin and Member; Owner is not offered as a creatable/promotable role. The route is guarded by `users.manage`, which the client policy grants only to Owner by default.
- Added defensive UI guards that hide role changes for the signed-in account and all Owner accounts, and prevent deactivation of the signed-in account or any Owner account. This reduces accidental lockout and prevents the screen from presenting Owner account changes as ordinary operations.
- Marked `users.manage` as a non-delegable Owner-only capability in the client policy and disabled its override control. This matches the inspected SQL RPC contract, which requires the caller's actual role to be Owner rather than relying on a permission override.
- Added unit-test source for these target-account constraints. Tests have not been executed.
- Backend source review: the checked-in RBAC migration defines Owner-only role/active/permission RPCs, rejects self role/active/override changes, records audit events, prevents loss of the last active Owner, and restricts direct role/active table updates. The user-creation Edge Function also verifies an active Owner and accepts only Admin or Member. These are source-level findings only; this pass did not verify that the same migration/function versions are currently applied to the live Supabase project.
- Important distinction: the SQL role RPC can promote another account to Owner, and the activation RPC can deactivate another Owner when at least one active Owner remains. The Flutter screen intentionally does not expose either operation. Any future Owner lifecycle UI needs a separate explicit product/security decision.
- Backend permission mismatch identified: `has_codex_permission()` applies per-user overrides to `users.manage`, and the `app_users` SELECT policy accepts that permission, while mutation RPCs still require the caller's actual Owner role. The frontend now prevents granting this override, but any pre-existing `users.manage = true` override could still broaden user-directory reads at the database layer. This needs a new, reviewed migration that makes `users.manage` strictly Owner-only and reconciles existing overrides before production; no migration was created or applied in this frontend pass.
- No Supabase schema, RLS, RPC, Auth, user records, production branch, or Vercel settings were changed. Flutter analyze/tests and authenticated role tests remain outstanding.


## 23. Responsive layout foundation (2026-12-08)

- Added shared responsive breakpoints in `lib/core/layout/responsive.dart` and a reusable `ResponsiveContent` width constraint to prevent oversized desktop content while preserving narrow viewport width.
- Updated the application shell: compact navigation rail begins at 700 logical pixels; extended rail begins at 1200; desktop content is centered and capped at 1680 logical pixels. Smaller screens retain bottom navigation; labels are hidden on very narrow screens below 360 logical pixels to preserve touch target space.
- Applied responsive content constraints to the dashboard, clients, client details/forms, CRM activity and pipeline, tasks/forms, reports, settings, profile, user management, notifications, Finance, HR, AI, Chat, and Projects. Page-level direction wrappers now inherit the app locale instead of forcing RTL; the app currently remains Arabic because full English translations are not complete.
- Reworked dashboard KPI and quick-action sizing to use available content width instead of the full device width. CRM and task summary cards now wrap to multiple rows on narrow devices. Finance KPI columns adapt between phone, tablet, and desktop widths. Chat's split pane and pipeline stage widths adapt for compact screens.
- Added viewport regression test source for 320, 390, 768, 1024, 1366, and 1920 logical-pixel widths, plus breakpoint classification tests. The tests use Flutter's test viewport API.
- Validation status: source changes and test files are committed to the feature branch. Flutter SDK is not available in this execution environment, so `flutter analyze`, `flutter test`, and visual QA on real Android, tablet, and desktop devices have not been run. Treat this as an implemented responsive pass, not a verified release-ready result.
- No backend, Supabase, database, Auth, RLS, main branch, or production deployment changes were made.


## 24. Backend integration pass (2026-12-08)

### Live Supabase inventory
- Confirmed project `CODEX SYSTEM` (`oogqvkespiaevnmuvozb`) is `ACTIVE_HEALTHY` on PostgreSQL 17.12.
- Live public schema currently exposes 21 application tables. RLS is enabled on every listed application table.
- Live counts: 3 active app users; 0 clients, CRM activities, tasks, projects, internal messages, user preference rows, and most operational records; 1 audit log row.
- One active Edge Function exists: `codex-create-user`, with JWT verification enabled.
- Supabase reports no applied migration records, and `to_regclass('supabase_migrations.schema_migrations')` returns NULL. The repository has five SQL migration files, but the live database has no migration-history table to prove which ordered migration set produced the current schema. This is a deployment/reproducibility blocker for further DDL. No migration or schema change was applied during this pass.
- Supabase's October 30, 2026 Data API exposure change is relevant to future new tables: new tables are not automatically exposed. Any future table must be explicitly granted to the intended roles and protected with RLS.

### Preferences backend
- Confirmed `public.user_preferences` exists, authenticated users have table privileges, and its RLS policy scopes reads/writes to `current_firebase_uid()`.
- Added `UserPreferencesRepository` and Riverpod providers to load/save the authenticated user's existing preferences.
- App theme now follows the persisted `light`, `dark`, or `system` value. Settings can save theme mode and in-app task-notification preference only after the Supabase upsert succeeds.
- The Notifications screen now respects the saved in-app notification preference.
- English language selection remains intentionally unavailable: the database field supports `en`, but feature copy is still Arabic. The application remains Arabic to avoid presenting Arabic text under an LTR English locale.

### Internal messaging backend
- Confirmed `public.internal_messages` exists with RLS for sender, recipient, and team-wide messages. Authenticated grants include the operations needed for message reads, inserts, and recipient updates.
- Added a Supabase repository for active recipients, visible messages, direct messages, team announcements, and recipient read receipts. The chat screen now loads real rows, sends through Supabase, and lets recipients mark direct messages as read; RLS remains authoritative for direct/team announcement permissions.
- Checked `pg_publication_tables`: `internal_messages` is not currently included in `supabase_realtime`. Therefore this implementation uses explicit/manual refresh and does not claim live updates. Enabling Realtime requires a tracked, reviewed migration after migration-history reconciliation.
- The current live message table is empty; no demo messages or recipient identities were inserted.

### Security and operational findings
- Found duplicate permissive SELECT policies on `app_users`. One policy includes `has_codex_permission('users.manage')`; the live `has_codex_permission` function applies per-user overrides to all permission keys. The Owner-only UI now prevents exposing this override, but the database RPC still accepts `users.manage` as an override key. A future migration should make this capability non-delegable at the database layer and consolidate the overlapping read policies.
- The live `guard_client_assignment_fields` trigger maps the new roles through a compatibility function (Owner→admin, Admin→manager, Member→employee). It prevents Member archiving through the legacy employee check. The direct assignment update path and bulk assignment RPC should be reviewed together so assignment history cannot be bypassed by privileged table updates.
- Security advisor currently reports 13 authenticated-executable SECURITY DEFINER functions and leaked-password protection disabled. Many SECURITY DEFINER helpers are called by RLS policies, so blanket revocation would break authorization; each function needs a call-site review. Enable leaked-password protection in Supabase Auth Password Security settings before production.
- Performance advisor reports 19 foreign keys without covering indexes and 7 unused indexes. No indexes were added or removed; each candidate requires query-plan and usage review.
- No authenticated end-to-end CRUD/RLS tests were run because no test account credentials/session were supplied to this execution. Metadata inspection was read-only.

### Validation and scope
- Added unit-test source for preference and chat data-model parsing, and updated chat viewport tests for 320, 390, 768, and 1366 logical-pixel widths.
- Flutter Analyze and Flutter tests remain unexecuted in this environment; no CI workflow run was returned for the latest feature commits.
- No live schema, RLS, Auth settings, user data, production branch, or deployment configuration was changed.


## 25. Projects backend integration (2026-12-08)

- Re-inspected live `projects` and `project_members` policies after discovering that the earlier audit result was stale. Live RLS includes `projects_select_permission`, `projects_manage_permission`, and corresponding membership policies.
- Confirmed role matrix: Owner and Admin have `projects.view` and `projects.manage`; Member has `projects.view` but not `projects.manage`. The SELECT policy scopes Members to projects they own or are listed on in `project_members`.
- Added a Supabase projects repository using the existing schema fields: name, description, status, priority, start date, due date, owner UID, and creator UID.
- Replaced the unavailable Projects screen with a real RLS-scoped project list, empty/error/loading states, responsive cards/grid, status updates, and Owner/Admin-only project creation.
- Added a project creation form with validation for name and date ordering. Project ownership and creator are always taken from the authenticated Supabase UID, not user-entered values. Task creation can now optionally link to a project visible to the current user.
- Connected the Task creation form to the RLS-filtered project list so a task can optionally reference a project the current user is allowed to see.
- Updated navigation to show Projects as an active module. No sample projects or team members were inserted; the live project and project-member tables remain empty.
- Added model test source for project row parsing and database enum values. No authenticated project create/update/read test was executed.
- No schema or RLS changes were made. The missing migration-history table remains a blocker for future DDL and Realtime publication setup.



## 26. Backend reliability and permission-boundary review (2026-12-08)

### Client-side write confirmation
- Chat inbox now requests only the latest 100 messages, newest-first from PostgreSQL and then reverses the returned page for chronological display. This avoids loading an unbounded message history while keeping the newest activity visible.
- Chat read receipts now require the RLS-scoped update to return the target row. A zero-row update is surfaced as an error instead of being reported as a successful read receipt.
- Project status updates now require a returned updated row. A missing/hidden row is surfaced as a failure rather than a false success.
- Task updates and deletes now require a returned affected row. RLS-filtered zero-row operations are surfaced to the UI as failures.
- These are source-level changes only. No live rows were changed.

### RLS review
- Re-read live policies for `projects`, `project_members`, `internal_messages`, and `tasks`.
- Project SELECT is permission-gated and scopes non-managers to projects they own or are listed on. Project writes require `projects.manage`.
- Task SELECT is permission-gated and scopes non-team managers to tasks assigned to them or created by them. Task INSERT requires the current UID as creator and either team-task management or self-assignment. UPDATE requires task-management permission plus team-management or current assignee scope. DELETE requires team-task management.
- Internal-message SELECT is scoped to sender, recipient, or team-wide visibility with `team.view`. INSERT requires the current user as sender; team-wide inserts additionally require `messages.team_announce`. Read-receipt UPDATE is recipient-scoped.
- No policy, grant, table, or row was modified.

### Confirmed authorization gap requiring a tracked database migration
- Read the live definitions of `has_codex_permission(text)` and `set_codex_user_permission(text,text,boolean)`.
- `set_codex_user_permission` verifies that the caller is Owner and the target is an active non-Owner, but it accepts any key present in `public.permissions`. It does not reject the critical `users.manage` key at the database layer.
- `has_codex_permission` applies an existing per-user override before role defaults for non-Owner roles. Therefore, a direct call to the Owner-only RPC can create a `users.manage` override even though the UI hides that capability. The current override table was previously observed empty; this is a latent authorization gap, not evidence that it has been exploited.
- Required remediation: make `users.manage` non-delegable inside the database RPC and authorization path, then add authenticated SQL tests proving that Owner cannot delegate it and that ordinary delegable overrides still work.
- This change was deliberately NOT applied because the live project has no migration-history table while the repository contains SQL migration files. Establish a verified schema baseline and migration-history strategy before any DDL.

### Latest branch and validation state
- Latest implementation commit before this audit-note update: `2b2b60ec0abf8b9c1f33b3260feb61df3f75ae6d`.
- The branch compares 209 commits ahead and 0 behind the recorded `main` base SHA `40d3d5b7754dd7b37c564aa234788d22799070a5`.
- No GitHub Actions workflow runs or check runs were returned for the latest commit. The only commit status is Vercel failure: `Deployment rate limited — retry in 24 hours.`
- Flutter Analyze, Flutter tests, authenticated CRUD/RLS tests, and visual device QA remain unexecuted. The source changes are not a QA or release sign-off.
- No merge, pull request, production deployment, Supabase DDL, Auth configuration, RLS, grants, secrets, or live data changes were performed.


## 27. Phase 1 security hardening (2026-12-08)

### Live security posture verified
- Supabase project remains ACTIVE_HEALTHY on PostgreSQL 17.12.
- All 21 public base tables have RLS enabled.
- The inspected database session negotiated TLS 1.3 using TLS_AES_256_GCM_SHA384 (256-bit); PostgreSQL reports ssl=on and password_encryption=scram-sha-256.
- This session-level observation does not prove the project-wide SSL Enforcement setting is enabled for every inbound PostgreSQL connection. The Dashboard setting remains to be confirmed.
- Security Advisor reports 13 authenticated-executable SECURITY DEFINER functions and Leaked Password Protection disabled.
- The live app_users table has two permissive SELECT policies. PostgreSQL combines permissive policies with OR; the two policies have overlapping but non-identical access rules.
- The live set_codex_user_permission function still accepts users.manage as a permission override key. The authorization gap remains open pending a safe migration baseline.

### Source hardening committed to feature branch
- Android main manifest now declares INTERNET permission for release builds and sets android:usesCleartextTraffic=false.
- Vercel config now adds HSTS (max-age=31536000), X-Content-Type-Options, X-Frame-Options, Referrer-Policy, and a restrictive Permissions-Policy.
- Added docs/security/PHASE_01_SECURITY_HARDENING.md with verified findings, encryption/protocol policy, remediation steps, and release gates.
- Added supabase/tests/phase45_security_regression.sql to verify RLS coverage, prevent users.manage delegation, and preserve normal delegated permissions. It is intended for a disposable/staging database after the reviewed migration; it has not been run against production.

### Remaining blockers
- Repository contains five SQL migration files but the live project reports no migration records and no supabase_migrations schema. No DDL or migration was applied.
- Leaked Password Protection remains disabled.
- SSL Enforcement setting for incoming PostgreSQL connections is not confirmed.
- codex-create-user Edge Function currently uses wildcard CORS. Replace it with an explicit CODEX_ALLOWED_ORIGINS allowlist after the exact production and preview origins are confirmed. Its current active-Owner authorization check remains in place.
- Vercel headers are source configuration only and are not live until a successful deployment. The Vercel deployment was not triggered or verified.
- Android merged release manifest, release APK network behavior, web headers, and full Flutter tests have not been verified in a build/runtime.

### Scope and safety
- No Supabase schema, RLS, grants, Auth settings, SSL Enforcement, network restrictions, secrets, or live data were changed.
- No production deployment, PR, or merge to main was performed.
- Work remains on codex/phase-01-frontend-foundation.


### Post-change source verification (2026-12-08)
- Latest branch head after Phase 1 source updates: `3d942697dbef31d0d86a84c6d4732f3b17953217`.
- Re-fetched `vercel.json` from the branch and parsed it as valid JSON.
- Re-fetched Android main manifest and confirmed the INTERNET permission and cleartext-traffic prohibition are present in the main (release-merged) manifest source.
- Re-fetched the new SQL regression test and confirmed it uses UUID-shaped test identities and contains the non-delegable `users.manage` assertion.
- No GitHub Actions push workflow runs were returned for this head. These source checks do not replace an Android release build, Flutter tests, database regression execution, or a live Vercel header check.


## 28. Vercel production database wiring (2026-12-08)

- Confirmed the Vercel project `codex-system` is linked to this repository and the verified default domain is `https://codex-system-three.vercel.app`.
- Added production-only Vercel environment variables: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and `APP_ENV=production`. The publishable key is intentionally public/client-side; no service-role or secret key was added to Vercel client build variables.
- Updated `vercel-build.sh` to consume Vercel environment variables. Production builds now fail fast if Supabase URL or publishable key is absent. Preview builds without a dedicated staging backend compile without Supabase config, so they do not silently point at production data.
- Restricted the live `codex-create-user` Edge Function CORS allowlist to the verified default Vercel origin. JWT verification remains enabled and the active-Owner authorization check remains in place. Supabase confirms function version 2 is ACTIVE.
- Updated Vercel SSO protection to apply to Preview deployments only, leaving the default production domain accessible publicly while previews remain protected.
- Fixed six Dart compile issues surfaced by the latest Vercel build: missing TaskStatus import, non-const empty notification constructor, CRM enum labels, missing project access-policy provider import, and async callback type mismatch in user permission controls.
- Latest inspected Vercel build failed at Dart compilation before these fixes. A new build could not be triggered: Vercel returned HTTP 402 `api-deployments-free-per-day`, with retry-after 24 hours. No CLI deployment path was available in this environment.
- Therefore production deployment, post-deploy HTTPS headers, browser login, and authenticated CRUD are not yet verified. The production domain still references the previously deployed state until a successful deployment occurs.
- Database remains active with 21/21 public tables under RLS and three active app users. No database schema, RLS policy, or live user data was changed in this wiring pass.
