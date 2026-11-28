# Phase 59 — Finance Backend: Initial Design & Production Read-Only Audit

## Status
In progress — discovery and contract design only. No finance schema migration, repository CRUD, production data write, or deployment has been performed.

## Branch and baseline
- Branch: `phase59/finance-backend`
- Base: Phase 58 head `cd37cb45ef68af55745b2a8260e4236fe6412cf7`
- Phase 58 CI run `46082507136`: Analyze and Run tests both completed successfully.

## Confirmed architecture constraints
- Single-company CODEX workspace; no tenant selector and no per-row `company_id`.
- Owner / Admin / Member roles remain.
- Owner controls per-user permission overrides.
- PostgreSQL RLS and trusted server-side operations are the security boundary.
- Monetary values use PostgreSQL `numeric`, never floating point for persisted money.
- Every monetary record stores an ISO 4217 currency code; EGP may be the default, not a hardcoded universal currency.
- Financial records and audit history should be archived/soft-deleted rather than casually hard-deleted.
- No merge to `main`, production deployment, or production schema/data/auth/RLS/storage/secrets mutation without explicit approval.

## Repository evidence
- Finance UI currently lives in `lib/features/workspace/presentation/workspace_module_page.dart`.
- The module uses illustrative sample entries and session-only local state.
- Add transaction validates a positive amount but is explicitly temporary and not persisted.
- The UI currently exposes Overview, Transactions and Invoices.
- No proven Finance repository, DTO/domain model, durable persistence, or live finance service exists.

## Read-only production schema inspection
Project inspected: `oogqvkespiaevnmuvozb`.

- Public schema currently has no Finance tables for accounts, categories, transactions, invoices, invoice items, payments, or financial status history.
- Existing `permissions` catalogue has 26 keys; none are Finance-specific.
- Existing roles are Owner, Admin and Member with role defaults in `role_permissions`.
- Existing `audit_logs` stores actor, action, entity, before/after JSON and timestamp; Finance integration must preserve server-side audit integrity.
- Existing `app_users` uses legacy `firebase_uid` text identity; do not rename it as part of Finance work.
- Existing public tables inspected have RLS enabled; Finance tables must also enable RLS and receive narrowly scoped policies.
- Existing policy inspection does not establish a reusable Finance policy; do not copy generic authenticated access policies.

All database inspection above was read-only. No rows were inserted, updated, or deleted.

## Approved Finance scope — operational management\nThe user explicitly approved **operational financial management** for Phase 59. This release covers income, expenses, cash/bank/wallet accounts, categories, operational transactions, invoices, invoice items, payments and assigned-scope reports. It does **not** implement double-entry bookkeeping, journal entries, a chart of accounts, trial balance, balance sheet or statutory accounting. Those require a separate future phase and approval.\n\n### Domain contract groundwork committed on GitHub\n- `lib/features/finance/domain/finance_record.dart` defines typed operational entities and enum-to-database mappings.\n- Money and quantity values are represented as decimal strings in Dart; do not parse persisted monetary values through `double`. PostgreSQL `numeric` and server-side arithmetic will be authoritative.\n- `lib/features/finance/data/finance_repository.dart` defines the persistence contract; it is not yet a Supabase implementation.\n- `test/finance_domain_contract_test.dart` covers decimal-string validation, currency-code shape and enum mappings.\n\n## Candidate Finance domain (not yet migrated)
1. Accounts — cash/bank/wallet accounts with active/archive state and currency.
2. Categories — income/expense classification, with controlled parent-child rules if hierarchy is approved.
3. Transactions — income, expense and transfer entries; decimal amount, currency, effective date, account/category, description, status and actor metadata.
4. Invoices — invoice header, customer reference or safe snapshot, issue/due dates, currency, subtotal/discount/tax/total and lifecycle status.
5. Invoice items — description, quantity, unit price and line totals using exact decimal arithmetic.
6. Payments — one or more payments allocated to invoices, with payment method/reference/date and amount.
7. Status/audit history — immutable server-authored record of material financial state changes.

This is a proposal only. Accounting behavior (tax, discounts, transfers, reversals, partial payments, invoice numbering, exchange rates, opening balances and reconciliation) must be specified before SQL constraints and service behavior are finalized.

## Security and permission design requirements
- Add explicit permission keys only after the Owner/Admin/Member access matrix is approved.
- Distinguish viewing all financial data from viewing assigned/created records if scoped access is required.
- Enforce authorization in RLS and trusted RPC/Edge Function operations where multi-row invariants or audit writes must be atomic.
- Never trust a client-supplied actor UID, role, permission, balance, invoice total or status transition.
- Avoid exposing service-role credentials to Flutter.
- Verify SELECT + UPDATE policy pairing and UPDATE `USING` + `WITH CHECK` semantics.
- Do not create SECURITY DEFINER functions in exposed `public` without a reviewed need, explicit auth checks, and restricted EXECUTE grants.
- Review Data API exposure explicitly: Supabase announced that new public tables are no longer automatically exposed to Data API by default (enforced for all projects from 2026-10-30). RLS and API exposure are separate controls.

## Approved access decision — Admin Finance scope
The user explicitly approved: **Admin can see financial records assigned to that Admin only**. Admin must never gain company-wide Finance visibility through role defaults.

### Proposed enforcement model
- Owner: unrestricted, including all accounts, transactions, invoices, invoice items, payments, reports and audit history.
- Admin: rows where the authoritative `assigned_to_uid` equals the authenticated CODEX UID, and only when the effective permission key allows the operation.
- Member: all Finance permissions default to deny; access can be explicitly granted later by Owner through existing per-user permission overrides. Even if granted, row visibility remains assigned-user scoped.
- Categories: shared reference data visible only to users with `finance.view_assigned`; only Owner can create/update/archive categories.
- Accounts: Owner manages and assigns accounts; Admin sees only accounts assigned to them. Admin cannot reassign accounts or move transactions across another user's account.
- Transactions and invoices: Admin-created rows are assigned server-side to the authenticated Admin; caller-supplied `assigned_to_uid` is ignored/rejected. Admin cannot transfer ownership.
- Invoice items and payments: inherit access exclusively from their parent invoice; direct child-row access without a visible parent is denied.
- Reports and totals: must aggregate only rows visible under the same RLS policies; no unrestricted SECURITY DEFINER summary or default SECURITY DEFINER view.
- UPDATE policies must include both `USING` and `WITH CHECK` so an Admin cannot move a row out of their own scope.

### Initial permission catalogue proposal
- `finance.view_assigned`
- `finance.transaction.create`
- `finance.transaction.update_assigned`
- `finance.transaction.archive_assigned`
- `finance.accounts.manage`
- `finance.categories.manage`
- `finance.invoices.create`
- `finance.invoices.update_assigned`
- `finance.payments.record`
- `finance.reports.view_assigned`
- `finance.export_assigned`

Admin defaults: view assigned, create/update own transactions, create/update own invoices, record payments, and view assigned-only reports. Archive, account/category management and export are denied by default. Owner is unrestricted. Member defaults are all denied. Owner may override permissions for individual Admins/Members, but RLS scope is never widened by a client-supplied UID.

## Decisions and remaining product rules
- **Resolved — Admin visibility:** Admin sees only Finance records assigned to that Admin. RLS must enforce this on every parent and child table, regardless of client-side filters.
- **Safe default — Member:** no Finance permissions by default. Owner may explicitly grant selected permissions; row-level scope remains assigned-user only.
- **Resolved — Owner:** unrestricted access and the only role allowed to manage shared finance accounts and categories by default.
- **Still requires product confirmation before finalizing accounting constraints:**
  1. Approval rules: which actions require Owner approval (invoice issue, expense/payment, refunds/reversals, account changes)?
  2. **Resolved — accounting scope:** operational cashflow/invoicing only; double-entry bookkeeping and chart of accounts are out of scope for Phase 59.
  3. Tax and currency: which tax modes/rates are required initially? Is EGP the only initial currency or must multi-currency be supported from day one?
  4. Invoice rules: numbering format, editable/issued states, cancellation/credit-note behavior, and partial payment support.
  5. Offline writes: are Finance writes allowed offline, or read-only while offline?

## Supabase platform compatibility notes
- Supabase changelog (2026): `supabase-flutter v3` changes API typing/behavior; do not upgrade the current Flutter dependency without a dedicated compatibility phase.
- Supabase CLI v3 is local-first and changes hosted-project command behavior; keep current CLI pinned until migration scripts are reviewed.
- New public tables are not automatically exposed to Data API by default; explicitly configure intended exposure and grants when implementing the migration.
- Re-check current Supabase docs and changelog before any implementation or CLI upgrade.

## Acceptance criteria for Phase 59
- Approved Finance business rules and access matrix.
- Reviewed SQL migration(s) on an isolated development/test Supabase project only.
- RLS tests for Owner/Admin/Member and per-user overrides.
- Finance repositories/services with exact decimal mapping and robust error handling.
- CRUD lifecycle tests, duplicate/idempotency tests, invoice/payment invariant tests, audit verification and export authorization.
- UI switched from preview/session-only data to real repositories only after backend acceptance.
- Production rollout remains a separate explicitly approved action.
