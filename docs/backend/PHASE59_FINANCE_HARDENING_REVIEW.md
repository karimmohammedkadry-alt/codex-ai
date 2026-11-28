# Phase 59 — Finance Hardening Review

Updated: 2026-11-28  
Branch: `phase59/finance-backend`

## Verified against the branch's base migrations

The Finance schema references were checked against the existing migrations:

- `app_users.firebase_uid`, `app_users.role`, and `app_users.is_active` exist.
- `clients.id`, `clients.full_name`, and `clients.is_archived` exist.
- `current_firebase_uid()`, `current_codex_role_key()`, and `has_codex_permission(text)` are defined by the existing RBAC migrations.
- The existing role catalogue is `owner`, `admin`, and `member`.

This confirms the referenced column names and helper function names at source level. It does not prove that the Finance migrations execute successfully against a live PostgreSQL schema.

## Added in migration 004

File: `supabase/migrations/202611280004_phase59_finance_hardening_and_ledger.sql`

1. Adds explicit Owner-only permission keys:
   - `finance.invoices.issue`
   - `finance.invoices.cancel`
2. Revokes direct table privileges for Finance accounts and categories and removes direct Owner DML policies. Owner changes must use the validated RPCs.
3. Adds a database trigger that rejects transfers whose source and destination accounts do not share the same assigned Admin and currency. This prevents an Admin from seeing only one side of a cross-assignee transfer.
4. Adds a deferred invoice constraint trigger requiring at least one invoice line item at commit. It rejects null/empty item arrays atomically even though the trusted RPC inserts the invoice header before its items.
5. Hardens Finance audit trigger functions with a fixed `pg_catalog, public` search path.
6. Adds category mutations to the Finance audit trail.
7. Adds `finance_transaction_ledger`, a security-invoker view that expands a transfer into a source outflow and destination inflow. The underlying transaction RLS remains in force; totals must still be grouped by currency.

## Added in migration 005

- Allows payment recording for invoices in `issued`, `partially_paid` and `overdue` states.
- Keeps an invoice in `overdue` after a partial payment when its due date has passed; it becomes `paid` only when fully settled.
- Allows Owner cancellation of unpaid `overdue` invoices, while still rejecting cancellation after any payment.

## Added in migration 006

- Adds the RLS-invoker `finance_invoice_reporting` view.
- Derives overdue status at read time for issued/partially paid invoices past due, without requiring a scheduler or mutating the invoice row.
- Exposes paid and outstanding totals using the caller's RLS-visible payment rows. The view retains the invoice currency on every row.

## Added in migration 007

- Keeps transaction assignment aligned with the selected source account. Owner edits follow the account's assigned Admin; non-Owner writes that do not match are rejected.
- Prevents changing an account's assigned Admin or currency after it has transaction history. The safe workflow is to archive the old account and create a new one.
- Prevents changing a category's transaction kind after it has been used by a transaction.

## Dart contract updates

- Adds a typed `FinanceLedgerEntry` domain model.
- Adds a repository read method for the security-invoker ledger view, with date, account and currency filters.
- Adds RLS-scoped reads for invoice line items and invoice payment history.
- Adds explicit invoice issue/cancel permission keys. These actions remain Owner-only: they are not editable in the per-user override UI, and the client access policy rejects Admin/Member overrides for them.

## Remaining product and integration gaps

- Invoice creation currently assigns the invoice to its creator. There is not yet an Owner command to assign a newly created invoice to a selected Admin.
- The ledger and invoice-reporting views are consumed by the repository contract/adapter, but are not yet consumed by the Finance workspace UI.
- Finance UI remains sample/presentation state; do not silently present it as persisted data.
- Tax and discount are not implemented. Invoice totals are line subtotal only.
- Finance database migrations have not been applied or executed by PostgreSQL in this work session.
- No pgTAP or database integration tests have run. RLS, grants, trigger execution, definer ownership, concurrency and cross-user isolation still require database-level tests.
- No Production database, Auth, RLS, Storage, secrets or deployment were changed.

## Required database acceptance tests before integration

- Admin A cannot read Admin B accounts, transactions, invoices, invoice items, payments or invoice history.
- Member cannot access Finance by default; Owner sees all Finance rows.
- Admin cannot change `assigned_to_uid`, `created_by_uid`, invoice status, invoice totals, payment actor or audit metadata through table APIs or RPC parameters.
- A transfer between accounts assigned to different Admins is rejected; a same-assignee transfer produces one outflow and one inflow in the ledger view.
- Concurrent payment attempts cannot overpay an invoice; currency mismatch is rejected.
- Null/empty invoice items cannot commit; line totals and invoice totals are calculated by PostgreSQL.
- Only Owner can manage accounts/categories, issue invoices and cancel unpaid invoices.
- Finance audit rows and invoice status history cannot be modified directly by authenticated clients.
- Reports group by currency and never sum different currencies together.

## Validation status

GitHub Actions validates Flutter code only. A passing Flutter workflow is not a PostgreSQL migration or RLS test. The migration must remain marked unverified until executed against an approved non-production PostgreSQL environment with the acceptance tests above.
