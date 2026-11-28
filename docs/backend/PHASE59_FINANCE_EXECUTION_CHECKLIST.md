# Phase 59 — Finance Backend Preparation Checklist

## Approved scope

- User-approved: **operational financial management**.
- Included: cash/bank/wallet accounts, income/expense/transfer transactions, categories, invoices, invoice items, payments and assigned-scope reports.
- Excluded from Phase 59: double-entry bookkeeping, journal entries, chart of accounts, trial balance and balance sheet.
- Product decisions still required before final SQL constraints: approval matrix, tax/currency rules, invoice lifecycle/numbering, offline write behavior and account assignment semantics.

## Current execution boundary

- GitHub working branch: `phase59/finance-backend`.
- Supabase hosted Development Branch: **not created**. The connected Supabase organization rejected branch creation because branching requires Pro or higher.
- No production database, Auth, RLS, Storage, secrets, or deployment changes have been made.
- No paid test environment will be created unless the user explicitly approves a future cost.
- No merge to `main` or production deployment is authorized by this phase approval.

## GitHub validation status

- Previous Finance permission changes passed GitHub Actions run `46175964193`.
- The execution checklist commit `126d1cdf` triggered run `46176303109`; Analyze passed, automated tests were still running at last inspection.
- The latest domain-contract commits must also complete CI before they can be called validated.
- CI verifies Flutter analysis/tests only; it does not verify SQL, RLS, Supabase connectivity or runtime Finance workflows.

## Candidate schema draft (review only)\n- A candidate Finance schema/RLS migration has been committed at `supabase/migrations/202611280001_phase59_operational_finance_schema.sql`. It is a draft and **must not be applied** yet.\n- It adds accounts, categories, transactions, invoices, invoice items, payments, invoice status history, indexes, initial RLS and API grants, audit triggers, and Finance role-default rows.\n- This migration has not been run against PostgreSQL; SQL syntax, policy composition, concurrency and security behavior are unverified.\n- Remaining critical review: server-controlled assignment and invoice-number generation; exact invoice arithmetic/payment reconciliation; status lifecycle and reversal semantics; authorization-policy overlap (PostgreSQL permissive policies OR together); account transfer balancing; last-owner-independent finance audit; Finance grants and audit-log integrity; no test evidence yet.\n\n## Work now present on this branch

- Finance permission keys and client-side navigation policy.
- Admin defaults limited to assigned-scope operations.
- Member Finance permissions denied by default.
- Owner Finance permission editor labels.
- Permission catalogue and role-default tests.
- Initial Finance backend design and read-only production schema inventory.
- Operational Finance domain entities and enum/database mappings in `lib/features/finance/domain/finance_record.dart`.
- Decimal-string money/quantity representation to avoid binary floating-point persistence.\n- Create/update/payment command objects intentionally omit actor UID, assignment UID, invoice numbering, totals and status fields so trusted server logic owns those values.
- Finance persistence interface in `lib/features/finance/data/finance_repository.dart`.
- Domain contract tests in `test/finance_domain_contract_test.dart`.

The Finance repository is an interface only. There is no Supabase Finance repository implementation, no Finance SQL migration, and the Finance UI still uses session-only sample data.

## Safe validation path without a paid hosted branch

### Stage A — GitHub-only preparation

- Keep all changes isolated to this branch.
- Complete domain contracts, permission mapping, repository interfaces, migration review notes, and automated tests that do not require a live database.
- Keep sample/session-only Finance UI clearly identified as preview until repository integration is accepted.
- Ensure no production credentials or service-role secrets are added to the repository.

### Stage B — Local isolated database

The repository currently has a `supabase/migrations` and `supabase/tests` directory, but the inspected branch did not contain `supabase/config.toml`. Before running a local stack:

1. Check local Docker availability and the pinned Supabase CLI version.
2. Inspect current migration history and confirm local project config is absent before running `supabase init`; preserve existing migrations and tests.
3. Initialize/repair only the local Supabase configuration; do not link the CLI to the production project.
4. Create new migrations using `supabase migration new <descriptive-name>`; do not hand-invent migration filenames.
5. Start a disposable local stack, apply migrations locally, and seed synthetic test identities/data.
6. If Docker/CLI prerequisites are unavailable, report the blocker rather than falling back to production.

### Stage C — Database security acceptance

Required tests once a local isolated database is available:

- Owner can read/manage all Finance rows.
- Admin can read only rows assigned to that Admin.
- Admin cannot read another Admin's accounts, transactions, invoices, invoice items, or payments.
- Admin cannot reassign a row by changing `assigned_to_uid`; UPDATE policy checks both `USING` and `WITH CHECK`.
- Child rows inherit visibility from their parent invoice; direct access without a visible parent is denied.
- Member is denied by default; Owner-granted permission overrides permit only the explicitly allowed operation and do not widen assignment scope.
- Aggregates/reports contain only rows visible to the caller.
- Audit events are server-authored and cannot be forged or edited by a client.
- Data API grants/exposure and RLS are reviewed separately.
- No exposed view or function bypasses RLS; avoid unsafe `SECURITY DEFINER` logic.

## Exit criteria

Phase 59 is not database-complete until:
- Remaining Finance product rules are recorded.
- SQL migrations apply cleanly in an isolated database.
- RLS tests pass for all three roles and cross-assignment attack cases.
- Finance repositories/services pass automated tests.
- Invoice/payment totals and state transitions use exact decimal arithmetic and trusted server-side validation.
- Audit behavior and export scoping are verified.

Production rollout remains a separate approval and is out of scope here.
