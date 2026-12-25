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

**Status: connection awareness implemented; offline data and synchronization remain open.**

The app now probes the documented Supabase Auth health endpoint with the publishable API key, a seven-second timeout, strict HTTP 200 + GoTrue response validation, and a 20-second polling interval while the workspace is mounted. A bilingual workspace banner provides a manual retry when GoTrue is unavailable. This is only an Auth reachability signal; it does not prove Database, Storage, Realtime, Edge Functions, or individual write paths are healthy.

The app remains online-only for business data. No encrypted local database/cache, read-only offline business views, durable mutation outbox, server idempotency, or conflict-resolution flow has been introduced.

A server-side task-status idempotency primitive is now deployed: private ledger `private.codex_offline_task_operations` and RPC `public.apply_codex_offline_task_status`. It checks active-account/task permissions, task ownership, the caller's base `updated_at`, and existing dependency triggers; duplicate operation IDs return the recorded outcome, while stale versions return a conflict. The exposed public RPC is SECURITY INVOKER and delegates to a private SECURITY DEFINER implementation with an empty search path. Catalog verification confirmed no direct authenticated ledger access, authenticated-only RPC execution, and task RLS remains enabled. The Security Advisor remains at its pre-existing 34 authenticated-callable SECURITY DEFINER warnings. Added an isolated Flutter AES-256-GCM task-status outbox and sync service. The queue is per-user, bounded, stores task/version/status metadata only, and keeps conflict outcomes. It is not yet wired to task controls, sign-out cleanup, automatic retries, or conflict-resolution UI. No end-to-end operation was run.

A detailed staged design is recorded in `docs/OFFLINE_SYNC_IMPLEMENTATION_PLAN.md`. It requires:
1. Native encrypted SQLite and browser IndexedDB encrypted with AES-GCM, with per-install keys and strict account isolation.
2. Read-only offline views limited to records the current user was authorized to read, with visible stale-data timestamps.
3. An encrypted outbox initially limited to low-risk task status and notes; no finance, assignment, quote-status, or destructive operations.
4. Server-side idempotency and optimistic concurrency; version conflicts must be visible and never silently overwritten.
5. Separate Android, Windows, and Web acceptance, including logout/account switching, expired sessions, permission revocation, retries, and corrupted-cache handling.

No offline mutation queue or local business-data cache has been introduced in this tranche. This work must not be rushed into production because it changes data-consistency and device-loss risk.

## Verification boundaries

- The Flutter analyzer initially caught a malformed conditional widget-list declaration in the Sales UI on commit `bd76a9b`; it was corrected in `a234bec`.
- The connection-monitor UI change initially failed AppShell widget tests because its 20-second polling delay left a pending timer after widget disposal. The provider was corrected in `9e9bb09` to use a cancellable periodic Timer and close its stream on dispose.
- On `9e9bb09`, automatic Flutter analysis and all widget/unit tests passed; the Web release build passed. Windows build remained in progress at the latest check. Edge Function type-check passed on the later branch head. The Android APK build for the latest branch head was still in progress. This is not yet a full green platform verification.
- Vercel Preview for the newest branch head is blocked by the Vercel build-rate limit (`build-rate-limit`). The older Preview for `a234bec` reached READY, but it predates the HIBP/password changes. No Vercel plan upgrade or Production deployment was made.
- No Vercel Production deployment, PR merge, plan upgrade, employee account creation, fake production data, or test environment was performed.
- Flutter tests/analyzer/build remain deferred until the final test pass as requested.

## Release status

**Phase 1 is not yet release-ready.** The scoped Sales permission is implemented and catalog-verified. Backup/recovery, leaked-password protection on the Free plan, offline/sync, and final role-based acceptance remain open.