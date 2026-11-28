# Phase 59 — Finance Backend Preparation Checklist

## Current execution boundary

- GitHub working branch: `phase59/finance-backend`.
- Supabase hosted Development Branch: **not created**. The connected Supabase organization rejected branch creation because branching requires Pro or higher.
- No production database, Auth, RLS, Storage, secrets, or deployment changes have been made.
- No paid test environment will be created unless the user explicitly approves a future cost.
- No merge to `main` or production deployment is authorized by this phase approval.

## Verified GitHub validation

- Workflow run: `46175946161`.
- Job: `analyze-and-test` (`141074499923`).
- Result: **success**.
- Flutter setup: success.
- Dependency installation: success.
- Static analysis: success.
- Automated tests: success.

This verifies the current repository state on the branch; it does not verify database schema, RLS, Supabase integration, or runtime Finance behavior.

## Work already present on this branch

- Finance permission keys and client-side navigation policy.
- Admin defaults limited to assigned-scope operations.
- Member Finance permissions denied by default.
- Owner Finance permission editor labels.
- Permission catalogue and role-default tests.
- Initial Finance backend design and read-only production schema inventory.

Client-side access policy is a navigation/UX hint only. PostgreSQL RLS and trusted server-side operations must remain authoritative.

## Required product decisions before final schema

The following are blockers for a safe final migration and repository implementation:

1. Accounting scope: operational cashflow/invoicing or full double-entry bookkeeping.
2. Approval matrix: invoice issue, expenses, payments, refunds/reversals, and account changes.
3. Currency/tax: EGP-only initial release or multi-currency; tax-inclusive/exclusive modes and required rates.
4. Invoice lifecycle: numbering, draft/issued/overdue/paid/cancelled states, editing rules, credit notes, and partial payments.
5. Offline behavior: reject Finance writes while offline or queue them with conflict/idempotency controls.
6. Assignment semantics: whether accounts are assigned to one Admin, multiple Admins, or only transactions/invoices are assigned.

Do not silently choose defaults for these accounting rules.

## Safe validation path without a paid hosted branch

### Stage A — GitHub-only preparation

- Keep changes isolated to this branch.
- Complete domain contracts, permission mapping, repository interfaces, migration review notes, and automated tests that do not require a live database.
- Keep sample/session-only Finance UI clearly identified as preview until repository integration is accepted.
- Ensure no production credentials or service-role secrets are added to the repository.

### Stage B — Local isolated database (only after checking local prerequisites)

- Check whether Docker and the pinned Supabase CLI are available in the development environment.
- Inspect the repository's existing Supabase config and migration history before starting any local stack.
- Use a disposable local Supabase instance only; do not link or target the production project for schema writes.
- Create migrations using `supabase migration new <descriptive-name>`; never hand-invent migration filenames.
- Apply migrations locally, seed synthetic test identities/data, and test Owner/Admin/Member behavior.
- If local Docker/CLI prerequisites are unavailable, report the blocker rather than falling back to production.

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
- Product decisions above are recorded.
- SQL migrations apply cleanly in an isolated database.
- RLS tests pass for all three roles and cross-assignment attack cases.
- Finance repositories/services pass automated tests.
- Invoice/payment totals and state transitions use exact decimal arithmetic and trusted server-side validation.
- Audit behavior and export scoping are verified.

Production rollout remains a separate approval and is out of scope here.
