# Phase 59 — Implementation Status

Updated: 2026-11-28

## Scope
Operational financial management is approved. Double-entry accounting, journals, chart of accounts and balance-sheet features are excluded.

## Committed to `phase59/finance-backend`
- Finance domain entities and command models use decimal strings for money/quantity.
- Finance permission catalogue and Owner permission UI.
- Finance repository interface now accepts command objects that omit trusted actor/assignment fields and invoice totals.
- `SupabaseFinanceRepository` adapter added for RLS-scoped reads and named RPC mutation calls.
- Riverpod `financeRepositoryProvider` added; returns null when Supabase is not initialized, rather than silently using volatile sample data.
- Finance SQL review document records security blockers, agreed default business rules and acceptance criteria.

## Critical integration dependency
The Dart adapter expects these database RPCs, which are not yet implemented in the SQL migration:
- `finance_create_transaction`
- `finance_update_transaction`
- `finance_archive_transaction`
- `finance_create_draft_invoice`
- `finance_update_draft_invoice`
- `finance_record_invoice_payment`

Do not connect the UI to this adapter as a production path until the RPC migration, RLS, grants and database tests are complete.

## Current database state in the branch
- `202611280001_phase59_operational_finance_schema.sql` remains an un-applied draft.
- It has known RLS policy composition, server-side calculation, transfer, payment concurrency and audit-function issues. See `PHASE59_FINANCE_SQL_REVIEW_AND_COMPLETION_GATES.md`.
- No Production schema or data was changed.

## Validation
- GitHub Actions run `46177136451` was triggered by commit `444c13616230e8c4160bdbb1d7d8695700d0f5f3`.
- At the time this status was written, the job had completed checkout and was still setting up Flutter; dependency install, analyze and tests were pending.
- No successful CI result is claimed for the latest adapter/provider commits.


## Follow-up implementation update — 2026-11-28

Additional work committed after the initial status:

- `202611280002_phase59_finance_trusted_rpcs.sql`
  - Removes direct authenticated writes to transactions, invoices, invoice items, payments and status history.
  - Removes overlapping permissive write policies from the first draft.
  - Rebuilds parent-scoped read policies for invoices and child records.
  - Adds trusted RPCs for transaction create/update/archive, invoice draft create/update, invoice issue/cancel and payment recording.
  - Payment RPC locks the invoice row before calculating outstanding balance and inserting the payment.
  - Invoice line totals and header totals are calculated in PostgreSQL NUMERIC.
  - Issue/cancel transitions are Owner-only; cancelled or draft invoices cannot receive payments.
- `202611280003_phase59_finance_reference_data_rpcs.sql`
  - Adds Owner-only account/category save and archive RPCs.
  - Account assignment is restricted to active Owner/Admin identities.
- `SupabaseFinanceRepository` now calls the trusted RPCs for transaction, invoice, payment, account and category mutations.
- Repository contract exposes invoice issue/cancel and account/category management commands.

## Known remaining blockers — do not mark Phase 59 complete
- SQL migrations have not been applied to any database and have not been executed by a PostgreSQL parser/runtime in this work session.
- No pgTAP/database integration tests have been run. RLS policy composition, function ownership, grants and trigger behavior still require database-level verification.
- Account/category and invoice RPCs have not yet been exercised against the actual schema.
- Invoice issue/cancel permission keys are Owner-only in practice because the role helper grants Owner unconditionally; the explicit permission catalogue should still include them for clarity before UI permission management is finalized.
- Transaction transfers are represented as one transfer record with source and destination account IDs. Every report/balance calculation must count the source as an outflow and destination as an inflow; a dedicated reporting view/query remains to be implemented and tested.
- Invoice tax/discount behavior is not implemented in the current RPCs; totals currently use the sum of line items, with zero tax and zero discount. Do not display editable tax/discount controls until product rules and corresponding server calculations are added.
- The repository adapter is not yet connected to the Finance workspace UI.
- No production schema, data, Auth, RLS, Storage or secrets were modified.

## CI status at this update
- Adapter/provider commits through `444c136` have successful GitHub Actions runs.
- Latest SQL/RPC and repository contract commits have new Flutter validation runs in progress; no passing result is claimed for those latest commits yet.
