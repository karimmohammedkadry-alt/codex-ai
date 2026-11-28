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
- Migration 008 adds an Owner-only trusted invoice assignment RPC; the target must be an active Owner or Admin, and the change remains covered by invoice audit triggers.
- Adds typed Finance ledger domain model and repository method to read the transfer-aware SQL view with date/account/currency filters.
- Adds repository reads for invoice line items and payment history, both scoped by the parent invoice's database RLS.
- Adds a repository-backed Finance workspace route: account, transfer-aware ledger and invoice data load through the Finance repository; invoice detail reads its line items and payment history; transaction creation uses the trusted RPC and reports failures without inserting local demo rows.
- Adds draft invoice creation (one initial line item, due date, EGP) through the trusted invoice RPC; client selection, multiple-line editing and tax/discount controls remain future UI work.
- Adds transfer destination selection constrained in the UI to a matching currency and assigned Admin, with the database transfer trigger remaining authoritative.
- Adds Owner-only account and category management screens using trusted account/category RPCs; account assignment options are limited to active Owner/Admin users, with inactive current assignees shown only as disabled until reassigned.
- Adds assigned transaction editing and permission-gated archiving; the editor handles archived account/category references explicitly and validates transfer destination compatibility before submitting.
- Adds draft invoice editing with due-date and multiple line-item add/remove/update support; issued invoices remain immutable through this workflow.
- Adds date-range filters to the Finance workspace for transactions, ledger entries and invoices, using each repository query's correct inclusive/exclusive end-date semantics.
- Adds exact decimal-string aggregation for currency-specific ledger net movement summaries; arithmetic uses `BigInt` scaling rather than binary floating point, and tests cover mixed scales, signed values, large values, zero and malformed inputs.
- Adds unit tests for positive decimal parsing, currency-code validation and backend transaction-kind values.
- Adds invoice payment recording with method/reference selection through the trusted payment RPC.
- Adds Owner-only issue/cancel/reassign actions and permission-gated Admin payment/create/update actions in the Finance UI; invoice reassignment targets active Owner/Admin users and database RPC/RLS checks remain authoritative.
- Removes the unguarded app-bar mutation shortcut so write actions are reached through the permission-aware Finance action.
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
- Invoice creation still assigns the invoice to its creator initially; Owner can subsequently reassign it to an active Owner/Admin through the trusted RPC.
- Finance UI integration is substantially connected: account/ledger/transaction/invoice reads; transaction creation/edit/archive; Owner account/category management; draft invoice create/edit; issue/cancel and payment recording. Invoice client selection at creation, tax/discount controls, richer currency-aware totals and Finance export remain unimplemented.
- The new Finance screen still needs focused widget tests and visual/device acceptance.
- Tax and discount are not implemented; invoice totals are line-item subtotal only.
- Physical and end-to-end user acceptance testing remains outstanding.

## CI status

- Earlier Finance model/repository commits have successful Flutter Analyze and Tests runs, including run `46179342257`.
- The first Finance workspace integration runs `46179958993` and `46179966390` failed Analyze due to an unused import; the malformed intermediate invoice workflow commit `2f87c811504f887567ffec54e4ee51e01a472e18` also failed Analyze due to a literal escaped newline in a Dart action list. Both were corrected in later commits.
- Run `46180070171` for import fix commit `576247883606a23ffef6621785550cd3cd5ed5be` passed Analyze and Tests.
- Run `46180138747` for permission-gated invoice actions commit `7ebb6bf547a20b0b999f82abf38d6766e229b096` passed Analyze and Tests.
- Run `46180164413` for commit `78f234fa387c6b31ae1223db752639fbbd4f9498` passed Analyze and Tests; the workflow was completing its cleanup step at the time checked.
- Account/category UI run `46180515193` passed Analyze and Tests.
- Transaction edit/archive run `46180569900` and draft-invoice editing run `46180595475` initially failed Analyze because the transaction-list state field collided with an older `_transactions()` method. The state field was renamed and the obsolete method removed in commit `a1f0abb482af7bf341411293d15d09cfe21bf4c9`.
- The corrected transaction UI and Finance model tests passed Analyze and Tests in runs `46180656885`, `46180701872`, `46180735355`, `46180754833` and `46180766806`.
- Draft-invoice edit validation, status documentation and invoice-assignment migration/contracts/UI have newer CI runs in progress; do not treat the latest branch head as CI-complete until the newest runs pass.
- Flutter CI does not validate SQL migrations or PostgreSQL RLS behavior.

## Production safety

No Production schema, data, Auth, RLS, Storage, secrets or deployment was changed. Do not merge to `main`, deploy, or apply migrations to Production without explicit approval.
