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
