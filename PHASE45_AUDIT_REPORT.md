# Phase 45 — Repository & Live Database Audit

Date: 9 December 2026
Branch: `phase45-audit-integrity`
Base commit: `6a120d84814fad81dcfc58807da522cf35ce1e70`

## Verified live database state
- 47 public application tables were inventoried; every listed table has RLS enabled and at least one policy.
- `app_users`: 2 active Owners and 1 active Admin. No Member account exists, so a live Member-role acceptance test cannot yet be performed.
- Operational tables for clients, tasks, projects, attendance, employee targets, contracts, payments, subscriptions, expenses, social accounts, social metrics, and support tickets currently contain zero records.
- Existing system records include 1 audit log row, 2 notifications, 1 weekly owner report, and 2 weekly report files.
- The `owner-weekly-reports` Storage bucket exists and is private.
- The `support_tickets` table remains in the database but has zero rows. The product UI/route remains removed per the approved scope; no customer portal or support-ticket UI was reintroduced.

## Migration history discrepancy
- Supabase migration history currently lists 13 migrations.
- Several foundational SQL files exist in GitHub but are not represented in the migration history because earlier SQL was applied directly.
- The attendance self-update guard is live but is also absent from the migration history.
- Do not run a blind `supabase db push` until migration history is reconciled against the live schema.

## Security findings
- RLS is enabled on every inventoried public application table.
- Security Advisor reports 14 authenticated-callable SECURITY DEFINER functions. These include permission helpers and owner-validated RPCs; each must be reviewed by purpose and grants, not revoked indiscriminately.
- Supabase Auth leaked-password protection is disabled. This is an outstanding dashboard configuration item.
- No changes were made to Auth settings or SECURITY DEFINER grants during this audit.

## Phase 45 integrity fix applied
The lifecycle schema previously allowed a QA case, bug, or deployment to reference a phase from a different project because the foreign keys checked only the referenced row ID.

Applied directly to the live database:
- Added unique composite keys on `(id, project_id)` for project phases and QA cases.
- Replaced single-column optional references with composite foreign keys that require matching `project_id`.
- Preserved the intended behavior that deleting a referenced phase or QA case clears only the optional reference column.

Verification:
- Ran rollback-only SQL tests using two temporary projects created inside a transaction.
- Confirmed cross-project QA-to-phase, bug-to-phase, bug-to-QA-case, and deployment-to-phase references are rejected by PostgreSQL.
- Transaction was rolled back; no test projects, phases, QA cases, or bugs were retained.
- Verified delete behavior too: deleting a phase clears only the optional phase reference on QA/Bug/Deployment rows while preserving each record's project_id; deleting a QA case clears only a linked bug's qa_case_id.
- PostgreSQL server version: 17.12.
- Verified the project-insert trigger creates exactly eight distinct default phases in a separate rollback-only transaction; no test project or phases were retained.

The matching idempotent migration is stored at:
`supabase/migrations/20261209000200_project_lifecycle_same_project_integrity.sql`

## Flutter source review
- Found stale dashboard status copy claiming most ERP modules were not activated and a duplicated next-step message. Corrected the wording to reflect current modules and remaining operational tests.
- Existing Projects and Project Lifecycle pages are present and routed.
- The task-assignee dropdown already includes the current user as a fallback, so the previously noted empty-contact dropdown risk is mitigated in current source.
- Finance, subscriptions, projects, social and weekly reports have database-backed UI code, but zero operational records mean complete end-to-end business flows remain unverified.
- The ERP page still contains a separate project-creation/list surface in addition to the dedicated Projects module; this duplication should be reviewed in the navigation/product pass.

## Build verification at audit time
- Latest Android workflow run: `48180116624`.
- Flutter analyze: passed.
- Flutter tests: passed.
- Android APK build: failed in workflow 48180116624 at Java compilation. The generated plugin registrant could not find `com.mr.flutter.plugin.filepicker.FilePickerPlugin` from `file_picker 11.0.3` under AGP 9.1.1. No APK artifact was produced.
- First fix: pin `file_picker` to 13.5.0 and migrate XLSX import to the v13 `FilePicker.pickFile()` / `PlatformFile.readAsBytes()` API. The next CI run then exposed a dependency solver conflict: `share_plus 10.1.4` required `win32 ^5.5.3`, while `file_picker 13.5.0` requires `windows_file_picker` with `win32 ^6.3.0`.
- Second fix applied: upgrade `share_plus` to 13.3.1 and migrate export to `SharePlus.instance.share(ShareParams(...))`. The next analyze run found one more v11 file-picker API use in task attachments; migrated that flow to `FilePicker.pickFile()` and `readAsBytes()`, retaining the 25 MB limit and storage rollback behavior. A fresh CI run is required to validate all changes.
- Live acceptance testing with Member credentials and real project/client records remains outstanding.




## Storage inventory
- All three Storage buckets are private: `codex-private` (20 MB), `codex-task-files` (25 MB), and `owner-weekly-reports` (10 MB).
- Task-file upload/read policies are tied to active users, task permissions, and task assignment/creator or team-management scope. The attachment UI's 25 MB limit matches the bucket limit and its accepted Word/PDF MIME types.
- Owner weekly report storage policies are Owner-only for insert, select, and update.

## Role permission inventory
- Registered role-permission rows: Owner 59/59 allowed, Admin 48 allowed and 9 denied, Member 20 allowed and 28 denied.
- Confirmed Admin and Member have no `finance.view`, `finance.manage`, `subscriptions.view`, or `subscriptions.manage` access; Owner has full access.
- Admin can manage attendance, view all attendance, manage project phases/QA/bugs/deployments, and manage contracts, consistent with the operational role model.
- Legacy `tickets.*` permission rows remain for the retired support-ticket database objects. No tickets route/page is present; removal of legacy DB permissions/table is deferred until dependency review.

## Application route inventory
The current GoRouter configuration exposes these main routes: login, home, clients, CRM, tasks, chat, social, attendance, contracts, projects, project lifecycle, ERP, notifications, reports, settings, profile, and user management.

No dedicated routed page currently exists for Knowledge Base, Automation, AI Assistant, API Integrations, Infrastructure Monitoring/DevOps, Audit Log review, or Employee Target management. Related database tables/permissions do not mean those product screens or workflows are implemented. Finance and subscriptions are currently embedded in the ERP page rather than separate top-level routes. Sales pipeline and quotations also need a dedicated workflow review rather than being assumed complete from the CRM page.

## Next work
1. Finish Phase 45 source and database inventory, reconcile migration history safely.
2. Fix the remaining project/ERP duplication and dashboard accuracy after review.
3. Complete real Owner/Admin/Member acceptance testing.
4. Continue with CRM, client lifecycle, finance, and operational workflow verification.
