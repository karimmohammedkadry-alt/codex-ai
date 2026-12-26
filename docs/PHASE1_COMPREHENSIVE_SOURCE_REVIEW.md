# CODEX Phase 1 — Comprehensive Source Review

Review date: 2026-12-19  
Review branch: `codex/phase1-core-redesign-ai-foundation`

## Review boundary

This is a source-code and migration review, not a runtime acceptance test. No Flutter tests, analyzer, build, CI workflow, Supabase production migration, or Vercel deployment was run as part of this review.

The review covered the client directory and detail flows, CRM activity timeline, sales opportunities and quotations, contract and invoice screens, task repository/UI, and project lifecycle UI. Database findings were checked against the repository's migration source. Production behavior still requires an approved test window.

## Implemented on this development branch

### Clients
- Client list cards expose the phone number separately, with copy and direct-call actions.
- Client search includes name, company, phone, email, address, and custom fields.
- Client filters include status, sector, city, lead priority, source, acquisition channel, assignment state, assigned employee (where directory access is permitted), and phone availability.
- Clearing filters resets the full client filter set.
- Client cards and details identify the assigned employee (or clearly show self/unassigned), while respecting directory-read permissions. Client details expose direct calling, selectable contact details, last contact, and next follow-up.
- The edit form can set or clear the next follow-up date.
- The repository now persists existing custom fields and contact-summary fields rather than silently omitting them from client updates.

### CRM and activity history
- CRM activity cards show the client's phone and provide direct calling.
- Activity creation captures an optional contact outcome.
- Calls and other activity types can carry a scheduled follow-up, not only a standalone follow-up activity.
- The CRM timeline now reads both `client_activities` and `sales_activities`; sales-origin entries are visibly identified and remain read-only in CRM. Sales entries continue to be managed in the Sales module.
- CRM filters include activity type, pending follow-ups, overdue follow-ups, and the current employee's activities. Search includes client phone and activity outcome.
- Activity updates no longer include the immutable `client_id` column in their update payload. This matters because the current CRM permission migration explicitly limits which activity columns authenticated users may update.

### Sales
- Opportunity list has search plus stage, owner, and source filters.
- Quote-to-contract creation is shown only to users with contract-management permission; quote-to-invoice creation is shown only to users with finance-management permission.
- Opportunity owner and stage updates now call a guarded RPC rather than issuing direct table updates that conflict with the original creator-only `WITH CHECK` policy.

### Branch-only database migrations added
1. `20261219170000_secure_sales_opportunity_updates.sql` — adds `update_codex_sales_opportunity`, validating the active user, `sales.manage`, opportunity ID, and allowed stage values. It changes only owner/stage/probability metadata and leaves creator identity unchanged.
2. `20261219171000_sync_client_contact_summary.sql` — derives `clients.last_contacted_at` and `clients.next_follow_up_at` from both CRM and sales activity records.

Both initial migrations have now been applied to Production and recorded in the migration ledger. The atomic quotation/invoice workflow and its generated-column correction were also applied as separate migrations. The Sales UI depends on these server-side RPCs.

## Existing capabilities confirmed in source

- Sales opportunities and quotations, quotation items, quote-to-contract and quote-to-invoice paths.
- Contract status management, signature-status records, and conversion of active contracts to projects through `create_project_from_contract`.
- Invoice line items, PDF sharing, payment recording through `record_client_invoice_payment`, and guarded invoice status transitions.
- Task CRUD repository, assignment, due dates, and private task attachments.
- Project phases, project-linked tasks, membership/contribution data, and a timeline preview.

These are source-level confirmations only; they do not prove every workflow succeeds against the current Production data and policies.

## Confirmed gaps still requiring implementation or acceptance

### P1 — Workflow completion
- CRM and Sales now share a read timeline, but sales-origin activities are intentionally read-only in CRM. Editing/completion remains in the Sales activity screen; a unified write workflow would need a carefully permissioned cross-module design.
- The CRM feed can filter to the current employee, but it does not yet display a resolved employee name on every activity card.
- Sales quotation creation writes the quote and its items in separate requests with a compensating delete. Replace this with an atomic database operation before treating quote creation as transactionally complete.
- Invoice creation follows a similar parent/line-item multi-request pattern. Keep the current rollback path, but replace it with an atomic operation for stronger reliability.
- Invoice details now show the payment ledger entries, including amount, method, timestamp, reference, and notes. Receipt-file management and audited refund/reversal workflows remain unimplemented.
- Contract signatures currently store signer/status/provider metadata. No live external e-signature provider integration was verified in the reviewed UI.
- Contract document upload/preview/download was not found in the reviewed contract page.
- Sales opportunity and quote workflows still need a complete employee-level acceptance pass against actual role permissions and row-level policies.

### P2 — Operational completeness
- Tasks now include current-employee, unassigned/team, and priority filters. Richer project/client filters and a fuller task detail/edit workflow remain open.
- Project timeline is a phase-range and due-date preview; it is not a dependency-aware Gantt plan. Task start dates and dependencies are not represented in the reviewed implementation.
- Client follow-up summaries become activity-derived only after the new branch migration is applied; before that, the form can still save a manually selected next-follow-up date.
- Offline cache, mutation queue, and conflict-safe synchronization remain unimplemented. The current product remains online-only.
- Centralized localization and full RTL/LTR page-by-page acceptance remain open.
- AI Agent foundation and its permissioned tool execution are a separate planned workstream and are not complete because this review focused first on the client/CRM/sales operating path.

## Migration and release controls

- The four historical filename/version mismatches were reconciled after verifying the corresponding Production functions, generated columns, triggers, and active social-sync cron job.
- The branch now contains 154 migration files and Production has 154 ledger entries. All migration names and versions are aligned; there are no remaining missing or extra migration entries.
- New Production migrations now include guarded sales-opportunity updates, client contact-summary synchronization, atomic quotation/invoice creation, generated-line-total correction, SECURITY INVOKER sales RPCs, atomic standalone invoice creation, payment receipts and reversals, reversal locking/state corrections, task dependency RPCs, and the Phase 1 workflow foundations. The local migration filenames and all 154 Production ledger versions are aligned.
- No `main` merge, Vercel deployment, or Production release was performed. Flutter tests, analyzer, and build have not yet been run.

## Closure rule

A module is not considered complete because its UI exists or a commit was created. Closure requires:
1. Source review of UI, repository, database constraints, RLS, and permissions.
2. An approved runtime test plan with real role-based scenarios.
3. Verification of success and failure paths, including transaction rollback and audit history.
4. A recorded acceptance decision before Production release.


## Follow-up implementation tranche — atomic sales workflow and user-role UX

- User creation now presents the system hierarchy explicitly: Owner (visible but not creatable through ordinary user onboarding), Admin, and Employee.
- Employee department display uses Sales, Marketing, and Media labels. The existing database key `social` is retained as a compatibility key for the Media department; no destructive data rename is performed.
- Sales quotation creation now calls a single database RPC that inserts the quotation and all line items in one transaction. Standalone invoice creation and invoice-from-quotation creation both use single-transaction RPCs; neither path performs parent-plus-items multi-request saves.
- Invoice-from-quotation creation now calls a single database RPC that validates the accepted quotation and copies its line items in one transaction.
- Quotation status and the linked opportunity's Won transition now share one database transaction.
- These source changes are not runtime-accepted until the migration history is reconciled and approved test scenarios are executed. No Production migration, Flutter test, analyzer, build, CI workflow, or Vercel deployment is claimed by this commit.


## Production database verification — 2026-12-19

- All 145 local migration files now match the 145 Production ledger entries by both name and version.
- The four historical timestamp mismatches were reconciled by confirming the corresponding deployed objects before renaming local migration files to the already-recorded Production versions.
- Four new migrations were applied and verified in the Production ledger: `secure_sales_opportunity_updates`, `sync_client_contact_summary`, `atomic_sales_quote_invoice_workflows`, and `fix_generated_line_totals_in_atomic_sales`.
- Database transaction tests passed using a rollback-only transaction: invalid quotation items were rejected without leaving a parent quote; a valid quotation and its two items were created; quote status transitions to sent/accepted succeeded; an invoice and its two items were created; a second active invoice for the same quote was rejected; unauthenticated quotation creation was denied.
- The first database test exposed that both `line_total` columns are generated columns. A corrective migration removed attempts to write those columns, and the transaction tests passed after the correction. The four sales RPCs were then changed to `SECURITY INVOKER`; the RLS transaction test passed again. The Security Advisor returned to 17 SECURITY DEFINER warnings (the same set recorded before this sales tranche), with no additional warnings from the new sales RPCs.
- These database tests do not replace the Flutter widget/unit suite or role-by-role UI acceptance. No Flutter test, analyzer, build, GitHub Actions run, merge, or Vercel deployment has been completed.


## Task workflow update — 2026-12-19

- Added project and client filters to the task list.
- Task creation can now link an optional project as well as a client.
- The task details/attachments sheet now shows description, status, priority, due date, linked client/project, and estimated/actual minutes before the attachment list.
- Project names are resolved only when the signed-in user can read the project directory; task access does not implicitly grant project-directory access.
- This is a source-level UI update only. Full task editing, start dates, dependency-aware scheduling, and runtime UI acceptance remain open.


## Standalone invoice atomicity update — 2026-12-19

- The invoice register's manual invoice form previously still used separate parent and line-item requests even after invoice-from-quotation had been converted. This was identified in source review and fixed.
- Manual invoice creation now calls `create_codex_invoice`, which validates the client, invoice number, dates, line items, discount, and tax; computes totals on the server; and inserts invoice plus all line items atomically.
- The function uses SECURITY INVOKER and relies on the existing Finance RLS policies; the UI no longer inserts invoice rows or line items directly.
- Rollback-only database verification passed under the authenticated Owner role: valid two-line invoice created under RLS, total amount computed as expected, invalid line item rejected without leaving a parent invoice. No real invoice or payment data was retained.


## Phase 1 continuation — people, contracts, tasks, dependencies, and AI foundations

Review update: 2026-12-19 22:xx Cairo time.

### People and permissions
- The user creation dialog exposes Owner (protected and not creatable through normal onboarding), Admin, and Employee.
- Employee departments are Sales, Marketing, and Media. The legacy `social` database key remains unchanged for compatibility and is displayed as Media.
- Individual permission overrides remain available through the existing user-management UI. The server-side role and permission RPCs remain the enforcement boundary.
- A full per-role screen-by-screen acceptance pass is still required; hiding a navigation item is not a substitute for RLS.

### Task details and project scheduling
- Task list filters include project and client in addition to status, assignment, and priority.
- Task details expose description, status, priority, due date, linked client/project, time estimates, and attachments.
- A permission-aware task edit dialog now allows editing task title, description, priority, assignee, client, project, due date, and status.
- Project task creation now captures an optional start date. Project workspace displays task dependencies and provides a dependency picker.
- The project timeline now renders task start/end ranges and dependency links, rather than only due-date markers.
- Database migration adds `tasks.start_at` and `task_dependencies`. A trigger rejects dependencies across projects and rejects cycles. RLS is enabled and write access requires `tasks.manage`.

### Contract documents and signing
- Added a private Storage bucket `codex-contract-documents`, metadata table `contract_documents`, and permission-checked upload/read/delete policies.
- Contract UI now supports uploading PDF/Word/image documents and opening them through short-lived signed URLs.
- Signature records now have provider request/status fields and a deduplicated provider event ledger.
- **A live e-signature provider is not yet connected.** No provider credentials or webhook verification secret were supplied. The new fields/event ledger are integration foundations, not proof of an actual legally binding provider flow. Provider selection, credentials, API adapter, webhook signature verification, and end-to-end callback acceptance remain open.

### AI Agent foundation
- Added RLS-protected tables for agent profiles, tool declarations, runs, and scoped memory.
- Added a management dialog to create and enable/disable Agent profiles by department.
- Existing AI Assistant continues to handle analytics and approved-action workflows.
- **Agent tool configuration UI, run orchestration, model-provider integration, memory lifecycle, human approval UI, and actual tool execution are not yet complete.** No agent is enabled by this migration alone.

### Migration and verification update
- The workflow foundation schema was applied to Production and verified: the new task dependency, contract document/signature event, and AI Agent tables exist and have RLS enabled.
- Rollback-only database acceptance verified that a same-project dependency can be created, a cycle is rejected, and cross-project dependencies are rejected. The transaction was rolled back; no test projects or tasks were retained.
- Local migration files and Production migration ledger now both contain 152 entries, with exact version and name alignment. Two idempotent workflow-foundation migration entries are present in the Production ledger and have matching local files.
- Supabase Security Advisor currently reports 19 authenticated-executable SECURITY DEFINER functions and leaked-password protection disabled. The 19-function warning includes existing privileged RPCs; the new workflow-foundation trigger is not SECURITY DEFINER. Each privileged RPC still requires individual authorization review.
- Flutter widget/unit tests, analyzer, and build have **not** been run. This review is not a full runtime acceptance sign-off.

### Remaining work before Phase 1 closure
1. Finish live provider selection and credentials for electronic signatures, then verify create/send/callback/decline/expire paths.
2. Add contract document versioning, replacement history, and download audit events.
3. Complete AI tool registry UI, strict tool schemas, server-side execution runtime, scoped memory, approvals, cancellation, retries, and audit traces.
4. Add task dependency editing/removal, dependency-aware blocking/status enforcement, and full timeline acceptance on real projects.
5. Run Flutter unit/widget tests, analyzer, platform builds, and role-by-role RLS acceptance in a controlled test environment.
6. Perform a page-by-page visual audit across all 33 routes in Arabic/English, RTL/LTR, desktop/tablet/mobile, light/dark/system themes. The current work reuses shared page components but does not claim that every screen has passed this visual audit.
7. Do not merge to `main` or deploy to Vercel until the acceptance record is approved.


## Expanded workflow foundations — 2026-12-19

- Employee creation now presents **Owner / Admin / Employee**. The legacy database role `member` remains the internal Employee key. Employee departments are labeled **Sales / Marketing / Media** while the old `social` department key remains unchanged for existing users. Owner provisioning remains protected.
- The permission-driven navigation continues to determine which screens appear; individual permission overrides remain the mechanism for custom access. The page-by-page visual redesign is not yet complete.
- Task records now support start dates and optional project links. Task details show their client/project and schedule. Project lifecycle has a dependency-aware timeline view, and task details can update predecessor links through one atomic RPC. Database guards reject self/cross-project/cyclic dependencies.
- Contract document upload/preview metadata and private storage bucket are present. Contract signature records/events store provider metadata, but no external e-signature provider has been connected yet.
- AI Agent foundations include agent profiles, enabled tools tied to the permission catalog, model/memory controls, run records, approval records, and queryable tool-call traces. Run request and approval/rejection transitions were tested under RLS. Actual agent execution, tool adapters, and model-cost metering are still open.
- Payment history now supports private receipt metadata/storage, pending reversal requests, and approved/rejected reversal records. Approved reversals update invoice balances without deleting original payment rows. The workflow records external refund evidence; it does not itself transfer money through a bank or payment processor.
- Receipt metadata and private bucket policy were verified. A full binary upload/download through the Flutter app has not yet been run.
- Supabase Security Advisor currently reports 19 SECURITY DEFINER functions executable by authenticated users and one leaked-password-protection warning. Two additional SECURITY DEFINER review RPCs were added for AI-run approval and payment-reversal approval; both enforce active-user/permission checks, use an empty search path, and revoke public/anon execution. The warning remains visible for review.
- Flutter widget/unit tests, analyzer, and build have not run. The repository workflow is not configured to run on this development branch, and no pull request was opened to avoid triggering an unintended Vercel Preview. No merge to `main` or Vercel deployment occurred.


## Knowledge Base private attachment follow-up — 2026-12-25

A private attachment workflow has been added to the Knowledge Base without exposing public URLs. Production migration `20261225175012_knowledge_article_private_attachments` creates the metadata relation and a private 20 MiB Storage bucket with article-aware RLS policies. The Flutter article dialog supports upload, 5-minute signed URL access, and manager-only deletion. Article deletion is restricted while attachment metadata exists. Catalog checks verified RLS, three table policies, three Storage policies, private bucket configuration, and no anon SELECT privilege. No Production article or attachment test data was created; actual binary upload/download acceptance remains pending.
