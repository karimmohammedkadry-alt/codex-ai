# CODEX Migration Effect Review — Non-Social Hardening Set

**Date:** 2026-12-15  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Review branch:** `audit/migration-reconciliation-2026-12-15`  
**Supabase project:** `oogqvkespiaevnmuvozb`

## Scope and safety

Reviewed the 11 restored non-Social migration SQL files against live PostgreSQL catalog state and the current Flutter source. All database inspection was read-only. No SQL was executed, no database/schema/permissions were changed, no application code was changed, and no Production deployment occurred.

## Executive result

**Do not treat the 11-migration set as fully validated for production.** Most reviewed policy changes are present in the live catalog, but two concrete finance integrity/availability issues were found, plus one broader active-account guard consideration. These must be addressed in a separately reviewed migration before considering another push.

## Confirmed blocker 1 — Invoice payment RPC cannot update paid_amount

The migration `20261214203912_restrict_finance_mutation_surfaces.sql` revokes all UPDATE privileges on `public.client_invoices` from authenticated and grants UPDATE only on `status, updated_at`.

The existing `public.record_client_invoice_payment(uuid,numeric,text,text,text)` function is **SECURITY INVOKER**, and it updates `client_invoices.paid_amount` as part of recording a payment. The Flutter invoice page calls this RPC directly using the authenticated Supabase client.

Live privilege checks returned:
- `has_column_privilege('authenticated', 'public.client_invoices', 'status', 'UPDATE') = true`
- `has_column_privilege('authenticated', 'public.client_invoices', 'updated_at', 'UPDATE') = true`
- `has_column_privilege('authenticated', 'public.client_invoices', 'paid_amount', 'UPDATE') = false`

**Impact:** a normal authenticated invoice payment request cannot complete its invoice balance update. Depending on transaction behavior, the payment insert and invoice update are in one RPC transaction, so the failed update should roll back the attempted payment as well. This is a confirmed production-facing regression based on the current grants, function security mode, and app call path.

**Safe fix options to evaluate:**
1. Convert the RPC to a tightly scoped SECURITY DEFINER function, retaining explicit active-account/finance.manage checks, fixed empty search_path, row locking, strict amount validation, and narrow EXECUTE grants; or
2. Grant the minimum required UPDATE privilege on `paid_amount` to authenticated and rely on the existing trigger gate plus RLS, after verifying the function's full write surface.

Do not apply either option until its exact SQL and test cases are reviewed.

## Confirmed blocker 2 — Invoice-linked payments can still be deleted directly

The same finance hardening migration removes broad UPDATE capability and restricts UPDATE of `client_payments` to non-invoice payments, but it does not replace the existing DELETE policy.

Live catalog evidence:
- `client_payments_delete` still allows authenticated users with `finance.manage` to delete any row.
- `has_table_privilege('authenticated','public.client_payments','DELETE') = true`.
- The live DELETE policy has no `invoice_id IS NULL` condition.
- The invoice payment RPC updates `client_invoices.paid_amount`, but no equivalent reversal logic is invoked by direct deletion.

**Impact:** a finance manager can delete an invoice-linked payment without recalculating the parent invoice's paid amount/status. This can leave the invoice ledger inconsistent.

**Safe fix options to evaluate:**
- Deny direct DELETE for invoice-linked payments and require a dedicated reversal/refund RPC that locks the invoice, writes a compensating audit record, and reconciles paid amount/status; or
- Restrict direct deletion to `invoice_id IS NULL` only, with a separately approved reversal flow for invoice-linked rows.

Do not silently delete or rewrite existing payment history.

## Review note 3 — active-account checks are not textually present in every RLS policy

The live catalog currently has 178 authenticated policies on non-Social public tables:
- 100 include `private.is_active_codex_account()` textually.
- 78 do not.

This is not automatically a bypass. The live `private.current_firebase_uid()` returns NULL unless the authenticated identity maps to an active `app_users` record, and `private.has_codex_permission()` returns false when the UID is NULL or role is disabled. Several unguarded policies rely on those helpers or self-UID predicates.

**Required follow-up:** classify the 78 policies by their authorization path. Add an explicit active-account predicate only where a policy can authorize a disabled/unmapped account; do not blanket-rewrite all policies or touch Social policies.

## Other reviewed areas

- Anonymous table grants: no PUBLIC or anon table grants were found on the 18 tables listed in the anonymous privilege revocation migration.
- Authenticated DDL privileges: the reviewed migration removes TRUNCATE, TRIGGER, and REFERENCES from authenticated on the specified non-Social tables. No evidence of an intended client need for these privileges was identified.
- AI action review/execution: live RPC definitions are SECURITY DEFINER with empty search_path; EXECUTE is granted to authenticated and the functions enforce active-account and AI permission checks. The live insert policy constrains pending proposals and blocks client-supplied reviewer/execution metadata.
- CRM activities: live scoped policies are present; UPDATE column grants exclude client_id and performed_by_uid, preserving those ownership fields.
- Client CRUD: live policies use the explicit permission model. The current client form preserves existing assignment but does not expose assignment selection during client creation, so the insert trigger's restriction on direct non-null assignment does not conflict with the currently reviewed form.
- Single/bulk assignment: both RPCs require clients.assign and an active Member target. Bulk assignment checks the caller's visibility scope.
- WhatsApp templates: live write policies require whatsapp.manage; column-level UPDATE grants prevent changing id/creator/created_at through the authenticated API.
- Export audit: live RPC is SECURITY DEFINER with empty search_path and checks the permission corresponding to each export type.

## Required test cases before production approval

### Invoice payments
1. Owner/Admin with finance.manage records a partial payment: payment row inserted and paid_amount/status updated atomically.
2. Full payment changes status to paid.
3. Payment greater than remaining balance is rejected without inserting a payment.
4. Member without finance.manage is rejected.
5. Concurrent payments cannot overpay the same invoice.
6. Audit log captures payment creation and invoice balance/status change.

### Payment deletion/reversal
1. Direct DELETE of an invoice-linked payment is rejected.
2. Non-invoice payment deletion follows the approved finance policy.
3. Reversal RPC updates the invoice balance/status atomically and preserves an immutable audit trail.
4. Unauthorized users cannot reverse payments.

### Active account / RLS
1. Active Owner/Admin/Member behavior respects current permissions and individual overrides.
2. Disabled account cannot read/write any non-Social business data through any policy path.
3. Unmapped Auth identity cannot access business data.
4. Existing Social policy behavior remains unchanged.

## Decision

The restored source files and version/name alignment remain useful, but the non-Social hardening set is **not approved for production application** until the two finance blockers are resolved and tested. This document is review evidence only.

## Explicit exclusions

- No SQL was executed against Supabase.
- No database data/schema/permissions were modified.
- No Social code, data, or policy was changed.
- No Production deployment.
- Leave Management remains excluded.


## Corrective change prepared on the review branch

After identifying the two finance blockers, a corrective migration draft was added:

- `supabase/migrations/20261215130000_fix_invoice_payment_integrity.sql`
- `supabase/tests/finance_invoice_payment_integrity.sql`

The draft:
1. Converts the invoice payment RPC to a narrowly permission-checked SECURITY DEFINER function with an empty search_path, preserving atomic invoice/payment updates despite restricted client column grants.
2. Restricts generic invoice-linked payment INSERT, UPDATE, and DELETE paths so invoice-linked payment history is changed only through the payment RPC.
3. Restricts invoice deletion to draft invoices with no linked payments, preserving the app's draft rollback behavior.

**Important:** the corrective SQL is source code on this review branch only. It has not been run against Production or any database. The regression SQL test has been authored but has not been executed because no disposable Supabase database is currently available in the connected project inventory. It must be run against an isolated test database before this migration can be approved for production.


### Follow-up static validation (no temporary database)

The corrective draft was tightened after inspecting the live trigger and policy definitions:

- The invoice-delete guard now uses a dedicated `SECURITY DEFINER` trigger function with an empty `search_path`, so its linked-payment existence check is not affected by a finance user's RLS visibility on `client_payments`.
- The invoice payment RPC sets `codex.payment_rpc` only around the atomic paid-amount/status update, matching the live invoice guard trigger's expected gate.
- The draft-invoice deletion path used by the Flutter UI remains available; paid/sent/cancelled invoices remain protected by the draft-only RLS delete policy.
- The SQL regression script now covers authenticated-vs-anonymous RPC execution, direct paid_amount privilege denial, partial and final payments, invalid precision/method, overpayment rejection, rejection of cancelling a partially paid invoice, ledger-to-invoice total reconciliation, direct insert/update/delete restrictions for invoice-linked payment rows, paid invoice protection, legacy payment-linked draft protection, and safe draft rollback deletion.

Read-only catalog checks confirmed the current trigger, column grants, FK definitions, and exact RLS policy names used by the corrective migration. No SQL test was executed. Without an isolated database, static inspection cannot prove that PostgreSQL accepts and runs the migration end-to-end, nor can it validate trigger/RLS interactions under real authenticated sessions. The corrective migration remains **unverified and not approved for production**.


### Additional finance integrity issue — cancellation after partial collection

Review of the Flutter invoice page and live invoice status trigger found that the UI allowed cancellation from `partially_paid` and `overdue`, and the database trigger accepted cancellation while `paid_amount > 0`. This could leave a cancelled invoice carrying collected funds without a refund/reversal record.

A corrective source change is now included in the review branch:
- The invoice status trigger rejects cancellation whenever `paid_amount > 0`, using SQLSTATE `23514`.
- The Flutter invoice page hides the cancel action for invoices with a collected balance and refuses the same transition client-side.
- The SQL regression test attempts cancellation after a partial payment and verifies that both status and paid amount remain unchanged.

This is a source-level correction only. It has not been applied to Supabase and the SQL test has not been executed. A proper refund/reversal workflow is still required before cancelling an invoice that has received funds.


## Attendance integrity issue — self check-in accepted client-controlled values

Live RLS and trigger inspection confirmed that self-service INSERT policy correctly limited the employee identity, and an existing UPDATE trigger already restricted employees to a single check-out near server time. However, the INSERT path did not have an equivalent trigger guard. A client could attempt to submit an arbitrary work date, backdated/future check-in timestamp, forged attendance status, notes, or a pre-filled check-out value while inserting their own row.

### Source correction added on the review branch

- Added `20261215150000_guard_self_attendance_checkin.sql`.
- Self-service check-in now requires the current active account, matching employee/creator identity, current Africa/Cairo work date, and a check-in timestamp close to server time.
- Self-service cannot choose status/source/manager notes or submit a check-out in the same insert.
- Server-authored `created_at` and `updated_at` values replace client-supplied values.
- Existing `attendance.manage` managers retain the correction/import path.
- Added `supabase/tests/attendance_self_checkin_guard.sql` to exercise backdating, future timestamps, forged status/notes and pre-filled check-out rejection.

### Verification status

The live RLS/trigger/function definitions and attendance constraints were inspected read-only. The new migration and behavioral test are source artifacts only; neither was executed. The test must run as an authenticated active non-manager in a non-Production project. No Production database changes were made.


## Follow-up execution record — 2026-12-15

The original read-only audit above records the state before the user's later explicit instruction to apply the two pending corrective SQL files. Following that instruction:

- Applied `20261215130000_fix_invoice_payment_integrity.sql` as migration `fix_invoice_payment_integrity`.
- Applied `20261215150000_guard_self_attendance_checkin.sql` as migration `guard_self_attendance_checkin`.
- Applied `20261215170000_create_attendance_shift_tables.sql` as migration `create_attendance_shift_tables`.
- Verified the RPC, invoice status guard, invoice-delete guard, self-check-in trigger, all three new tables, RLS flags, policies, and migration ledger entries through catalog queries.
- Ran `supabase/tests/finance_invoice_payment_integrity.sql` in a rollback transaction. The first run exposed a mismatch between the test's expected zero-row delete and the actual intentional BEFORE DELETE trigger exception. Updated the test to expect `foreign_key_violation`; the rerun passed.
- Ran `supabase/tests/attendance_self_checkin_guard.sql` inside a rollback transaction under a synthetic active Member identity; passed.
- Added and ran `supabase/tests/attendance_shift_schema.sql` inside a rollback transaction; assignment-overlap rejection, snapshot calculation, Member own-row reads and Member write denial passed.
- Verified all synthetic fixture identities and business rows were absent after rollback.

The original 11 SECURITY DEFINER advisor warnings were not broadly revoked. The invoice payment RPC is intentionally SECURITY DEFINER because it must atomically write the payment ledger and protected invoice balance; it checks active-account status and `finance.manage`, uses an empty search_path, and EXECUTE is revoked from PUBLIC/anon and granted only to authenticated. The advisor now reports 12 such functions; this new warning is expected for the explicitly permission-guarded RPC and should be tracked rather than "fixed" by disabling the RPC.

No Flutter build, Android build, production web deployment, Storage change, or Social change was performed.

## Phase 66 follow-up — source filename alignment (2026-12-19)

The Phase 66 branch aligned four non-Social migration filenames with their exact production ledger version prefixes. The source contents were verified byte-for-byte before the old paths were removed:

- `20261215132907_add_erp_view_permission.sql`
- `20261215132552_fix_invoice_payment_integrity.sql`
- `20261215132553_guard_self_attendance_checkin.sql`
- `20261215132658_create_attendance_shift_tables.sql`

No SQL body was edited during the four filename alignments, and no migration was replayed. The Social scheduler filename/version mismatch remains intentionally excluded. The employee department/project contribution migration was later applied successfully to Production as version `20261219164505`; its rollback-based regression script remains unexecuted and should be run only in an isolated disposable database.


## Phase 66 static review — employee departments and project contributions (2026-12-19)

Static inspection of the pending `20261219164505_employee_departments_and_project_contributions.sql` found invalid single-dollar PL/pgSQL delimiters and references to authorization helpers in the wrong schema. The live CODEX helpers are `private.is_active_codex_user()`, `private.current_firebase_uid()`, `private.current_codex_role_key()`, and `private.has_codex_permission(text)`.

The Phase 66 branch corrected the migration source to use the existing private helper layer, replace `private.has_codex_permission(text)` rather than introduce a separate public permission helper, preserve the Owner-only `users.manage` guard, and use an empty search path for SECURITY DEFINER functions. Contribution writes are restricted to the guarded RPC, duplicate employees are rejected, and the trigger serializes changes per project.

A new rollback-based regression script was added at `supabase/tests/employee_departments_project_contributions.sql`. It covers department defaults, explicit permission overrides, the Owner-only permission boundary, contribution total validation, duplicate/non-member rejection, atomic preservation after rejected updates, and Member read/write scope.

**Verification boundary:** source-level static checks passed for balanced function delimiters, helper schema references, and contribution-table grants. The migration was subsequently applied successfully to Production and post-apply checks confirmed the tables, RLS, grants, RPCs, and department permission seed rows. The rollback-based regression script has not been executed; run it only against an isolated disposable database. No synthetic test fixtures were inserted into Production.
