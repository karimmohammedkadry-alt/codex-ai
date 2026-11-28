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
- The transfer-aware ledger and invoice reporting views are consumed by the repository contract/adapter, but are not yet consumed by the Finance workspace UI.
- The Finance workspace UI is still sample/presentation state and is not connected to durable Finance data.
- Tax and discount are not implemented; invoice totals are line-item subtotal only.
- Physical and end-to-end user acceptance testing remains outstanding.

## CI status

- GitHub Actions run `46178201216` for commit `970bd686c6ef7035955cf3c33802c84028c0e721` completed successfully.
- Migration 004 triggered a new Flutter validation run; its result must be checked separately.
- Flutter CI does not validate SQL migrations or PostgreSQL RLS behavior.

## Production safety

No Production schema, data, Auth, RLS, Storage, secrets or deployment was changed. Do not merge to `main`, deploy, or apply migrations to Production without explicit approval.
