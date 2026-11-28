# Phase 59 — Finance SQL Review & Backend Completion Gates

## Scope decision
The approved scope is operational finance only: cash/bank/wallet accounts, categories, income/expense/transfer transactions, invoices, invoice lines, payments, operational reports and audit history. Double-entry bookkeeping, journal entries, chart of accounts, trial balance and balance sheet are excluded.

## Branch safety
- Work is confined to `phase59/finance-backend`.
- No merge to `main`, production deployment, production migration, production Auth/RLS/Storage/secrets change, or paid Supabase branch.
- The existing SQL migration is a draft and has not been applied.

## Review findings in the current draft
The current migration at `supabase/migrations/202611280001_phase59_operational_finance_schema.sql` is not safe to apply yet.

1. **Conflicting UPDATE policies:** transaction update and archive policies are separate permissive policies. PostgreSQL OR-combines permissive policies, so the archive policy can broaden the update path. Consolidate update/archive authorization into one policy or use restrictive policy design, and pair every UPDATE `USING` with a strict `WITH CHECK`.
2. **Owner write path is inconsistent:** some insert/update checks require the caller to be the assigned user even though Owner must be able to manage all rows and assign Admins. Use an explicit Owner path while preventing Admin reassignment.
3. **Account ownership model is incomplete:** accounts are Owner-created and assigned to one Admin. Transaction creation must verify the account belongs to the caller (Admin) or the caller is Owner, and the transaction assignment must be derived by the trusted database operation, not trusted from client input.
4. **Transfers are not atomic:** a transfer must validate both source and destination accounts, same currency, allowed ownership scope, and create the paired ledger effects atomically. A single row with a destination account is insufficient unless balance/report queries consistently account for both sides.
5. **Invoice totals are client-writable:** subtotal, discount, tax, total, line totals, status, invoice number, actor and assignment must be server-owned. Recompute totals from validated invoice-line inputs in a single database transaction.
6. **Payment overrun / currency checks are incomplete:** recording a payment must lock the invoice row, verify currency, reject cancelled/draft invoices, reject payment totals above the invoice total, and update paid/partially-paid state atomically. Concurrent payment attempts must not overpay.
7. **Invoice lifecycle is incomplete:** draft edits, issue, cancellation and payment state transitions need explicit RPCs and an immutable status history. Direct client status writes must be revoked.
8. **Audit trigger privilege boundary needs redesign:** the draft uses `SECURITY DEFINER`. Any such trigger function must have a fixed search_path, a minimal owner, no client EXECUTE privilege, no dynamic SQL, and must not leak unrestricted access through a callable public RPC. Prefer a narrowly scoped trigger function and verify audit insert grants/ownership. Do not use SECURITY DEFINER merely to bypass RLS.
9. **Child table access must inherit parent scope:** invoice items, payments and status history must be inaccessible unless the parent invoice is visible. Child writes must only occur through the trusted invoice/payment RPCs.
10. **Category/account constraints are incomplete:** validate category kind against transaction kind; prevent inactive/archived accounts/categories from new use; prevent cross-currency account transfers.
11. **Data API exposure and SQL grants are separate:** enable RLS on every exposed table and explicitly grant only the required table/column privileges. Keep audit/status-history tables read-only to clients.
12. **Migration idempotency:** policies and triggers need safe drop/recreate guards, and role/permission seeds must not overwrite an Owner's intended per-user overrides.

## Initial product rules to implement unless the user changes them
- Currency: multi-currency from day one; EGP is the default UI currency, never a universal hard-coded constraint. Invoice, line items and payment currency must match.
- Tax: support zero or one invoice-level percentage tax for initial release; tax rate is stored on the invoice as a decimal percentage and tax amount is server-calculated. No country-specific tax filing or withholding logic in this phase.
- Discounts: invoice-level fixed amount only in initial release; reject negative values and discounts greater than subtotal.
- Invoice numbering: server-generated, unique, per-calendar-year sequence; draft numbers are allocated only when the draft is created. No client-provided invoice number.
- Partial payments: supported; no payment may exceed outstanding balance. Cancelled invoices cannot accept payments.
- Cancellation: only an unpaid invoice may be cancelled in Phase 59. Paid/partially paid invoice reversals and credit notes are deferred and must not be simulated by editing/deleting payments.
- Approvals: Owner-only account/category management; Admin can create/update own transactions, create/edit own draft invoices and record payments against assigned invoices. Issuing or cancelling an invoice is Owner-only in the first release. Members are denied by default; Owner may grant specific permissions but never widen row visibility beyond assignment.
- Offline: Finance writes require an online server confirmation in Phase 59. Cached reads may be shown with a clear stale/offline indicator; do not queue money mutations offline.
- Assignment: each account is assigned to one Admin; each transaction and invoice belongs to one assigned Admin. Owner can see/manage all. Admin sees only assigned records. Child records inherit parent scope.

## Required database service boundary
The Flutter client must not write invoice totals, invoice number, status, actor UID, assigned UID, payment totals, account balance, audit rows, or status history directly. Use authenticated RPCs with `SECURITY INVOKER` where possible and narrowly reviewed `SECURITY DEFINER` only when an atomic multi-row operation genuinely requires it. Every RPC must derive actor identity from `public.current_firebase_uid()`, check `public.current_codex_role_key()` and `public.has_codex_permission(...)`, and reject caller-supplied actor/assignment values.

Required RPC contracts:
- `finance_create_transaction`: create income/expense or paired transfer; derive actor/assignment and validate accounts/category.
- `finance_update_transaction`: update allowed fields only; never permit Admin reassignment or creator rewrite.
- `finance_archive_transaction`: archive only within assigned scope; no hard delete.
- `finance_create_draft_invoice`: create header + lines, generate invoice number, compute all totals.
- `finance_update_draft_invoice`: lock draft, replace/validate lines and recompute totals.
- `finance_issue_invoice`: Owner-only issue transition and immutable history.
- `finance_cancel_invoice`: Owner-only cancellation of unpaid invoice.
- `finance_record_invoice_payment`: lock invoice, validate outstanding balance/currency, insert payment, update status and history atomically.
- `finance_get_summary`: use caller-visible rows only; no unscoped SECURITY DEFINER aggregate.

## Required automated acceptance tests
- Owner can view/manage every Finance row; Admin A cannot see Admin B rows; Member denied by default.
- An Owner-granted Member permission still cannot read another assignee's records.
- Admin cannot spoof `assigned_to_uid`, `created_by_uid`, `recorded_by_uid`, role or actor.
- Admin cannot move a row to another assignee through UPDATE.
- Invoice line totals and header totals are recomputed by the database, not accepted from the client.
- Draft-only editing; issue/cancel transitions are authorized and recorded.
- Two concurrent payments cannot make paid total exceed invoice total.
- Payment currency must equal invoice currency; cancelled/draft invoice payment rejected.
- Child rows cannot be read/written without visible/authorized parent.
- Transfers validate both accounts and create balanced source/destination effects atomically.
- Audit/status history cannot be modified or deleted by authenticated clients.
- Reports/aggregates match the same RLS-visible row set as detail queries.

## Current completion status
- Domain contracts and Finance permission catalogue exist on the branch.
- Initial schema migration exists as an un-applied draft.
- Supabase-backed repository implementation, trusted RPCs, complete RLS tests, UI integration and end-to-end validation remain incomplete.
- No claim of database execution or runtime verification is made.


## Owner invoice assignment — migration 008

- `202611280008_phase59_invoice_assignment.sql` adds the Owner-only `finance.invoices.assign` permission and `finance_assign_invoice` trusted RPC.
- The RPC locks the invoice row, verifies the actor is Owner, and only permits an active Owner/Admin target.
- The assignment change updates the invoice parent row; invoice item/payment visibility continues to inherit the parent invoice RLS scope.
- The UI exposes reassignment only to Owner and loads active Owner/Admin targets from the existing user-management repository.
- This migration is committed on the feature branch only. It has not been executed against PostgreSQL; validate its grants, helper permission behavior, audit trigger and cross-user RLS effects in an approved database test environment before release.
