# CODEX Phase 1 — Release Blockers Update (2026-12-25)

## Scope and release decision

This update records the state after the scoped Sales permission migration. It does not declare Phase 1 release-ready. No employee accounts were created for acceptance testing, and employee-account availability is intentionally not treated as a release blocker per the Owner's instruction.

## 1. Sales own-record permission

**Status: implemented in Supabase Production; source changes committed to the Phase 1 branch; role-level runtime acceptance remains pending.**

- Added `sales.create_own` as a distinct permission. The Sales department default is enabled; Marketing and Media defaults are disabled.
- `sales.manage` remains the team-wide manager capability.
- Sales members can create an opportunity only with themselves as owner, their own creator identity, and the initial `lead` stage.
- Sales members can update only opportunities assigned to themselves. A database trigger prevents changing the opportunity owner or creator through direct table writes.
- Sales members can create quotations only against a client they can access and, when linked to an opportunity, only against an opportunity assigned to themselves.
- Quotation reads, updates, and line-item mutations are scoped to their own quotations. Existing quotation lifecycle and commercial-history guards remain in force.
- The opportunity update RPC remains SECURITY INVOKER and relies on RLS. The quotation creation RPC remains SECURITY INVOKER. The quotation status RPC is SECURITY DEFINER but has an explicit active-account check, permission check, and creator-ownership check; execution is revoked from PUBLIC and anon and granted to authenticated only.
- The Flutter Sales page now exposes own-record creation and stage updates while hiding reassignment controls from non-managers.

Production catalog verification confirmed the permission row, enabled Sales department default, ownership guard trigger, 11 policies across the three Sales tables, SECURITY INVOKER for opportunity update and quotation creation RPCs, SECURITY DEFINER for the narrowly scoped quotation status RPC, and no anon EXECUTE on these mutation RPCs.

Migration ledger entries:
- `20261225135949_sales_create_own_permission`
- `20261225140423_guard_own_sales_quotation_opportunity_transition`
- `20261225140523_scope_own_sales_to_visible_clients`

The follow-up guards prevent a Sales member from transitioning a quotation into an opportunity now assigned to another employee, and ensure own-record opportunity/quotation writes reference a client visible to that caller.

The role-based end-to-end UI acceptance pass has not been run. No employee test accounts or fake production records were created.

## 2. Backup and recovery

**Status: not implemented — remains a release blocker.**

The connected Supabase organization is currently on the Free plan. Supabase's current documentation states that automatic daily database backups are included on Pro, Team, and Enterprise; Free projects should regularly export with `supabase db dump` and maintain off-site backups.

No backup destination has been approved or connected. No database dump, Storage object export, secrets escrow, or restore drill has been created. This is deliberate: customer records and private report files will not be copied into GitHub or an unapproved destination.

Storage requires an independent object backup; database backups contain Storage metadata, not the underlying files. Existing inventory included five private report objects in `owner-weekly-reports`.

Before automation can be safely enabled, the Owner must select a private external destination and provide its credentials through a secure secret mechanism. A restore drill also needs an approved recovery target; no new Supabase test project or branch will be created because the Owner has rejected a test environment.

References:
- https://supabase.com/docs/guides/platform/backups
- https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore

## 3. Password protection

**Status: partially mitigated in CODEX app flows; native Supabase protection remains unavailable on the current plan.**

Supabase's current Password Security documentation states that native leaked-password protection uses HaveIBeenPwned Pwned Passwords and is available on Pro and above. The organization is Free. No upgrade or paid add-on was made; the Security Advisor continues to report the native setting disabled.

A Free-tier fallback is now implemented:
- New account creation is screened server-side by `codex-create-user` v5 (ACTIVE, JWT verification enabled). It requires at least 12 characters and checks the Pwned Passwords range endpoint using k-anonymity. The Production CORS allowlist from v4 was preserved and the reviewed Preview origin was added.
- Profile password changes use a shared app service that applies the same 12-character minimum and HIBP range check before calling Supabase Auth.
- The full password and full SHA-1 digest are not sent to HIBP; only the first five hash characters are sent. The response is padded, and the suffix comparison happens locally. The flow fails closed if the screening service is unavailable.

This is a mitigation, not an equivalent replacement for Supabase Auth's native control: profile-change screening occurs in the client, so a caller using the Auth API directly can bypass the app-level check. Native leaked-password protection therefore remains an open platform-level release item.

References:
- https://supabase.com/docs/guides/auth/password-security
- https://haveibeenpwned.com/API/v3#PwnedPasswords

## 4. Offline and synchronization

**Status: connection awareness and limited task-status offline workflow implemented; full offline capability and acceptance remain open.**

The app now probes the documented Supabase Auth health endpoint with the publishable API key, a seven-second timeout, strict HTTP 200 + GoTrue response validation, and a 20-second polling interval while the workspace is mounted. A bilingual workspace banner provides a manual retry when GoTrue is unavailable. This is only an Auth reachability signal; it does not prove Database, Storage, Realtime, Edge Functions, or individual write paths are healthy.

A server-side task-status idempotency primitive is deployed:
- Private ledger: `private.codex_offline_task_operations`.
- Exposed RPC: `public.apply_codex_offline_task_status`.
- Production migrations: `20261225141538` and `20261225141736`.
- The public RPC is SECURITY INVOKER and delegates to a private SECURITY DEFINER implementation with an empty search path.
- It checks active-account and `tasks.manage` permissions, task ownership/team scope, locks the task row, compares the expected `updated_at`, and relies on existing task triggers for dependency/status transition rules.
- Duplicate operation IDs return the recorded outcome; a reused ID with a different payload is rejected; stale versions return `conflict`.
- Catalog verification confirmed authenticated EXECUTE, no anon EXECUTE, no direct authenticated access to the private ledger, and task RLS remains enabled. Security Advisor remains at its pre-existing 34 authenticated-callable SECURITY DEFINER warnings; the new public RPC does not add one.

The Flutter client now has an isolated `EncryptedTaskStatusOutbox` and `OfflineTaskStatusSyncService` in `lib/features/tasks/data/offline_task_status_sync.dart`:
- AES-256-GCM encryption with per-user key material in `flutter_secure_storage` and user-scoped associated data.
- Bounded to 100 operations / 64 KiB; stores task ID, target status, operation ID, base version, and timestamps only.
- Serialized writes, duplicate-operation checks, fail-closed handling when the encryption key is missing, per-user queue separation, and a `clearUser(uid)` deletion method.
- No client/customer details, attachments, passwords, access tokens, or finance data are stored.

**Now wired:** task checkboxes and status-menu actions enqueue encrypted operations before calling the guarded RPC. Existing-task edits cannot change status through the general save path. Pending operations retry when the task workspace opens or a status change is submitted. A visible queue summary shows pending items and conflicts; a conflict can be reapplied against the latest server version only after an explicit confirmation. Structured database rejections are not mislabeled as offline; transport failures retain the operation for idempotent retry.

**Now wired:** in addition to retry-on-workspace-open and retry-on-status-change, a foreground retry checks the encrypted queue every 30 seconds while the Tasks workspace is open and the Auth reachability probe reports online. Retries are scoped to the active Supabase user and stopped when the provider is disposed or the session changes. This is not an OS background worker and Auth reachability does not guarantee Postgres availability.

**Now wired:** a separate AES-256-GCM task snapshot stores up to 100 task records / 64 KiB of plaintext under the per-user secure-storage key with separate associated data. On network failure the Tasks list can fall back to this snapshot. The UI marks it stale/read-only, disables create/edit/delete and attachment/detail actions, and keeps task-status changes in the encrypted outbox; pending status is overlaid on the cached task. A successful online fetch refreshes the snapshot.

**Still open:** the snapshot is limited to the Tasks module and requires the signed-in session plus previously resolved task permissions to remain available. Clients, projects, CRM, finance, attachments and other modules have no offline cache. There is no OS-level background worker. On sign-out/account switch, the session-bound queue/snapshot is hidden from the next user; encrypted data/key are retained under the original UID rather than silently deleted. No end-to-end sync operation was run because Production task records must not be fabricated for testing. Finance, assignments, quote status, and destructive operations remain online-only.

The staged design is recorded in `docs/OFFLINE_SYNC_IMPLEMENTATION_PLAN.md`.

## Verification boundaries

- Current Production migration reconciliation: **259/259** SQL migration files match the **259/259** Production ledger entries by both version and name.
- Current public schema RLS inventory: **89/89** public tables have RLS enabled; no public base table was found without RLS. Four branch filenames were aligned to the already-applied Production ledger; SQL bodies were not changed and no migration was re-applied.
- Added and applied Production migration `20261225144751_guard_task_initial_state`: new tasks must start as `todo` with no actual start/completion timestamps.
- Added and applied Production migration `20261225175012_knowledge_article_private_attachments`: private Knowledge Base attachment table and bucket, RLS on metadata, three table policies and three Storage object policies. Catalog check confirmed the bucket is private, limited to 20 MiB, the attachment table has RLS enabled, and anon has no SELECT privilege. The Flutter Knowledge article dialog now supports upload, secure signed-link opening (5-minute expiry), and manager-only deletion for PDF, DOC/DOCX, XLSX, PNG/JPEG/WebP and TXT files. A follow-up policy migration `20261225175428_allow_knowledge_attachment_orphan_cleanup` allows managers to remove failed-upload orphan objects only within an existing article folder. A read-only SQL catalog regression script was added; it has not been executed in a test environment. Follow-up migration `20261225175715_revoke_knowledge_attachment_update_privilege` explicitly revokes all metadata table grants and restores only SELECT/INSERT/DELETE to authenticated; catalog verification confirms UPDATE is false for authenticated and all anon privileges are false.
- Production currently reports **12/12 Edge Functions ACTIVE**. A source-to-production comparison found seven stale deployed functions; all seven were redeployed from the reviewed branch source with their existing `verify_jwt` settings preserved. The entrypoint and required shared dependencies were then compared byte-for-byte against the branch and matched for all seven. The other five functions already matched source. The 34 authenticated-callable SECURITY DEFINER warnings all have an empty search path and an actor/permission guard marker in their function definitions; this is a static catalog screen, not a substitute for full behavioral review. Supabase critical-severity issue list is empty; no Performance warnings or Health issues were returned. Informational findings include 131 currently unused indexes (usage is low) and one private-schema RLS-enabled/no-policy notice for the login rate-limit table, which is intentionally inaccessible through client policies.

- The connection-monitor UI initially left a 20-second polling timer pending after AppShell test disposal. The provider was corrected in `9e9bb09` to use a cancellable Timer and close its stream on dispose.
- On encrypted-outbox code commit `52bfac2`, Flutter analysis and all widget/unit tests passed. Edge Function type-check also passed.
- Automatic CI initially exposed Flutter Web portability issues and a missing retry-provider import; these were corrected. On exact code head `7f214931a6ba1800bcd572a8085b7178d284fbd9`, Flutter analysis, all widget/unit tests, Web release build, Windows desktop release build, Android internal test APK build, and Edge Function type-check all passed. Web, Windows and Android artifacts were uploaded by GitHub Actions. The Android artifact uses Production Supabase configuration and is not a signed public release.
- Vercel Preview for exact code head `7f214931a6ba1800bcd572a8085b7178d284fbd9` reached **READY** at `https://codex-system-2sud7pgj0-codex-7d26.vercel.app`. The previous READY Preview was on older commit `8b864f0`. Preview build readiness is confirmed; manual browser/physical-device visual acceptance is still outstanding. No Vercel Production deployment/promotion or plan upgrade was made.
- No manual local test/analyzer/build was run. GitHub workflows ran automatically after branch updates. A subsequent UI hardening change now requires an external HTTP(S) post URL before recording a social item as published; its automatic CI is tracked against the latest branch head.
- No PR merge, Vercel Production deployment/promotion, plan upgrade, employee account creation, fake Production data, or test environment was performed.

## Other Phase 1 capability gaps still requiring completion or acceptance

- **Social publishing:** scheduled posts are still internal planning/status records; no provider-side dispatch is implemented. The latest UI change requires a valid external post URL before recording an item as published, and stores that URL as evidence. This is manual evidence recording, not provider-side publishing.
- **Gantt:** task start dates, dependency model/guards and a basic visual timeline exist; a complete Gantt editor, dependency visualization/editing, baselines, critical-path behavior and full date-range acceptance remain open.
- **AI Agent:** department-scoped runtime, approval controls and recovery primitives exist; request-to-approval-to-tool-execution, idempotency, cancellation, retry, cost reporting and failure recovery still need end-to-end acceptance.
- **Project profitability:** invoice/collection KPIs are scoped, but a reconciled project cost-allocation ledger is not complete; do not double-count `project_financials.actual_cost` and operational expenses.
- **Approval/workflow engine:** feature-specific approvals exist for AI runs, attendance periods and payment reversals; a reusable configurable multi-step workflow engine with definitions, delegation, SLAs and centralized audit history is not implemented.
- **Employee workspace:** role-aware navigation and employee task/attendance/target modules exist, but a fully distinct employee-first home/workspace and full device acceptance remain open.
- **Knowledge Base:** paginated article retrieval, revision history, and dedicated private article attachments are implemented. Full review/approval lifecycle and real binary upload/download acceptance remain open.
- **Attendance:** shift/schedule and monthly review schema/workflows are present in Production; actual device-based check-in, timezone, shift, approval and reporting workflows still need acceptance. Leave Management remains excluded.

## Release status

**Phase 1 is not yet release-ready.** The scoped Sales permission is implemented and catalog-verified. Backup/recovery, native leaked-password protection on the Free plan, cross-module offline read and OS-level background capability, end-to-end sync acceptance, and platform/visual acceptance remain open. Employee test-account creation is intentionally excluded from the release gate per the Owner's instruction.

### Production workflow verification corrections — 2026-12-25

- Subscription invoice generation is active in Production via \`codex-subscription-invoice-generation\` at 00:15 Africa/Cairo. The function creates idempotent **draft** invoices, advances billing dates, and expires subscriptions past their end date. Three consecutive daily cron executions succeeded (Dec 23–25). It does not charge cards or collect payment.
- The Owner-only role-change RPC in Production clears department-scoped permission-template assignments and clears department when setting Admin; the role/department trigger enforces supported combinations. No user record was changed during review.
