# Phase 59 — Implementation Status

Updated: 2026-11-28  
Branch: `phase59/finance-backend`

## Approved scope

Operational financial management only. Double-entry accounting, journal entries, chart of accounts, trial balance and balance sheet are excluded.

## Committed implementation

- Finance domain models and command objects use decimal strings for monetary values and quantities.
- Finance permission catalogue and Owner permissions UI are present.
- Repository contracts omit caller-controlled actor, assignment and invoice-total fields.
- `SupabaseFinanceRepository` uses RLS-scoped reads and trusted RPC mutations.
- Riverpod Finance repository provider returns null when Supabase is not initialized; it does not silently fall back to sample data.
- Migration 001 defines Finance accounts, categories, transactions, invoices, invoice items, payments and invoice status history.
- Migration 002 defines trusted transaction, invoice and payment RPCs, scoped read policies, payment row locking, server-side invoice totals and Owner-only issue/cancel actions.
- Migration 003 defines Owner-only account/category management RPCs.
- Migration 004 hardens direct-write access, transfer assignment/currency consistency, invoice line-item integrity, audit search paths and transfer-aware reporting ledger.
- Migration 005 corrects overdue invoice lifecycle behavior: overdue invoices accept payments, remain overdue while partially unpaid past due date, and may be cancelled only by Owner while unpaid.
- Migration 006 adds an RLS-invoker invoice reporting view with derived overdue state, paid total and outstanding total.
- Migration 007 keeps transaction assignment aligned with account ownership and blocks historical account-assignee/currency or used-category-kind changes.
- Adds typed Finance ledger domain model and repository method to read the transfer-aware SQL view with date/account/currency filters.
- Adds repository reads for invoice line items and payment history, both scoped by the parent invoice's database RLS.
- Adds a repository-backed Finance workspace route: account, transfer-aware ledger and invoice data load through the Finance repository; invoice detail reads its line items and payment history; transaction creation uses the trusted RPC and reports failures without inserting local demo rows.
- The Finance workspace no longer presents the previous hard-coded financial sample figures on the `/finance` route. It shows an explicit unavailable state when Supabase is not initialized.
- Adds explicit invoice issue/cancel permission keys. They remain Owner-only and are deliberately excluded from user-editable permission overrides.
- SQL review and implementation notes are documented in:
  - `PHASE59_FINANCE_SQL_REVIEW_AND_COMPLETION_GATES.md`
  - `PHASE59_FINANCE_HARDENING_REVIEW.md`

## Database schema compatibility review

The Finance SQL references were checked against the existing branch migrations. The referenced `app_users`, `clients`, and RBAC helper names exist with the expected fields/signatures. This is source-level compatibility review only; it is not proof of successful PostgreSQL execution.

## Remaining blockers — Phase 59 is not complete

- No Finance migration has been applied or executed by a PostgreSQL parser/runtime in this work session.
- No pgTAP or database integration tests have run.
- RLS policy behavior, SQL grants, SECURITY DEFINER ownership, trigger execution, concurrency and cross-user isolation still need database-level validation.
- Invoice creation currently assigns the invoice to its creator; Owner-to-Admin invoice assignment is not yet implemented.
- Finance UI integration is partial: account/ledger/invoice reads, invoice detail, and transaction creation are wired. Invoice draft creation, issue/cancel/payment actions, account/category management screens, date filters, and richer currency-aware totals remain to be integrated.
- The new Finance screen still needs focused widget tests and visual/device acceptance.
- Tax and discount are not implemented; invoice totals are line-item subtotal only.
- Physical and end-to-end user acceptance testing remains outstanding.

## CI status

- Earlier Finance model/repository commits have successful Flutter Analyze and Tests runs, including run `46179342257`.
- The Finance workspace integration commits `ed520376226341ce8e5bee4c3dbe723c5f0abe90` and `76333f3df2df08e4134fe44ebc926f59721ce8cb` triggered runs `46179958993` and `46179966390`; results are pending at the time of this update.
- Flutter CI does not validate SQL migrations or PostgreSQL RLS behavior.

## Production safety

No Production schema, data, Auth, RLS, Storage, secrets or deployment was changed. Do not merge to `main`, deploy, or apply migrations to Production without explicit approval.
