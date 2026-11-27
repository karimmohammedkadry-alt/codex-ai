# Phase 46 — Finance Foundation Design

**Status:** Design reviewed against the live schema; implementation and database migration are not yet applied.
**Target branch:** `phase46/finance-foundation`
**Production safety:** No production schema, rows, permissions, or deployment are changed by this document.

## 1. Current-state findings

The connected Supabase project currently has 21 public tables, all with RLS enabled. The existing authorization model contains three roles (`owner`, `admin`, `member`) and 26 permissions. There are no finance tables and no finance permission keys.

The current application already uses Supabase-backed repositories for CRM clients/activities, tasks, projects, and notifications. The existing `app_users.firebase_uid` field is the application's established Supabase Auth UID mapping; this phase must not rename it or reinterpret it without a separate migration plan.

## 2. Finance scope

Build the finance module in layers:

1. Chart of accounts.
2. Fiscal periods and period close controls.
3. Double-entry journal entries and journal lines.
4. Revenue and expense documents.
5. Sales invoices and payment receipts.
6. Payment allocations and outstanding balances.
7. Trial balance, general ledger, income statement, and balance sheet.

Initial display currency: EGP. Store currency as an ISO-style currency code on the company settings/document where appropriate; do not hardwire formatting into accounting calculations. Monetary values use fixed-precision `numeric`, never floating point.

Tax/VAT rates, invoice legal fields, e-invoicing integration, and Egyptian tax compliance rules remain configurable decisions and must be validated before production use. Do not silently assume a tax rate.

## 3. Proposed data model

### `finance_accounts`
- `id uuid primary key`
- `account_code text unique not null`
- `name_ar text not null`, `name_en text`
- `account_type text not null`: asset, liability, equity, revenue, expense
- `normal_balance text not null`: debit or credit
- `parent_account_id uuid null references finance_accounts(id)`
- `is_active boolean not null default true`
- `is_system boolean not null default false`
- `created_at`, `updated_at`

Rules: prevent deleting accounts referenced by journal lines; prevent parent cycles; prevent posting to inactive or header accounts; preserve account codes after use.

### `finance_periods`
- `id uuid primary key`
- `name text not null`
- `starts_on date not null`, `ends_on date not null`
- `status text not null`: open, closed
- `closed_at timestamptz null`, `closed_by_uid text null references app_users(firebase_uid)`

Rules: start must not exceed end; no overlapping active periods; posting is allowed only in an open period; reopening a closed period is Owner-only and audited.

### `finance_journal_entries`
- `id uuid primary key`
- `entry_number text unique not null`
- `entry_date date not null`
- `description text not null`
- `status text not null`: draft, posted, reversed
- `source_type text null`, `source_id uuid null`
- `created_by_uid text not null references app_users(firebase_uid)`
- `posted_by_uid text null references app_users(firebase_uid)`
- `posted_at timestamptz null`
- `reversal_of_id uuid null references finance_journal_entries(id)`
- `created_at timestamptz`, `updated_at timestamptz`

### `finance_journal_lines`
- `id uuid primary key`
- `entry_id uuid not null references finance_journal_entries(id)`
- `line_number integer not null`
- `account_id uuid not null references finance_accounts(id)`
- `description text null`
- `debit numeric(18,2) not null default 0`
- `credit numeric(18,2) not null default 0`

Constraints: debit and credit are non-negative; exactly one side is positive per line; unique (entry_id, line_number). A posted entry must contain at least two lines and total debit must equal total credit. Cross-row balance validation must run inside the posting transaction, not in a row CHECK constraint.

### `finance_documents` and `finance_document_lines`
A shared document header supports `sales_invoice` and `expense` types while keeping document identity, numbering, counterparty, issue/due dates, currency, subtotal, tax, total, status, notes, and creator/posting references in one consistent model. Lines contain description, quantity, unit price, tax configuration reference (nullable), and line totals.

Statuses: draft, issued, partially_paid, paid, void. Issued documents are not silently overwritten; corrections use a controlled credit/reversal workflow. Expense documents must be supported without pretending that every expense is a customer invoice.

### `finance_payments` and `finance_payment_allocations`
Payments record direction (in/out), amount, date, method, reference, currency, and creator. Allocations connect a payment to one or more documents and must not exceed either the payment's remaining amount or the document's outstanding balance. Payment posting creates the corresponding journal entry in the same database transaction.

## 4. Accounting invariants

- Every posted journal entry balances exactly: sum(debit) = sum(credit).
- Draft entries may be edited or deleted by authorized users; posted entries are immutable.
- A posted mistake is corrected by a reversal entry, never by editing posted lines.
- Posting, document issue, payment allocation, and journal creation are atomic database transactions.
- All journal amounts use `numeric(18,2)`; currency rounding is explicit and tested.
- No negative document totals or payment amounts.
- No posting into closed periods.
- Source references are unique where needed to prevent duplicate journal posting.
- Reports are derived from posted journal lines, not from draft documents or UI-only totals.

## 5. Permission model proposal

Add these permission keys only after the migration and authorization regression tests are reviewed:

- `finance.view` — view finance screens and reports.
- `finance.accounts.manage` — create/edit chart of accounts.
- `finance.entries.manage` — create and edit draft journal entries.
- `finance.entries.post` — post and reverse journal entries.
- `finance.documents.manage` — create/edit draft invoices and expenses.
- `finance.documents.issue` — issue/void documents under controlled rules.
- `finance.payments.manage` — record and allocate payments.
- `finance.periods.close` — close periods; Owner-only reopen remains a hard server-side rule.
- `finance.reports.view` — access financial statements.

Proposed defaults (subject to Owner approval):
- Owner: all finance permissions.
- Admin: view, draft entries/documents, payments, and reports; no period reopen.
- Member: no finance access by default, unless Owner explicitly grants specific permissions.

The app's existing per-user allow/deny overrides must be respected. UI hiding is not security; every table and RPC must enforce authorization server-side.

## 6. Security and database implementation

- Enable RLS on every new table in the exposed `public` schema.
- Grant only the minimum table privileges to `authenticated`; never expose service-role credentials in Flutter.
- Policies must use the existing server-side permission helper and the current Auth UID mapping. Verify helper behavior before relying on it.
- Do not authorize from user-editable JWT `user_metadata`.
- Direct client writes to posted journal lines, payment allocations, and issued documents should be denied.
- Use narrowly scoped transactional RPCs for posting, reversing, issuing, allocating, and closing periods. Avoid broad `SECURITY DEFINER` functions; if one is genuinely necessary, put it outside exposed schemas, pin `search_path`, validate `auth.uid()` and permission inside the function, and restrict EXECUTE grants.
- Index foreign keys, date filters, account codes, document numbers, and policy predicate columns.
- Audit every post/reversal/issue/void/period-close action with actor and before/after context.

Supabase's current RLS guidance requires RLS on exposed tables, explicit grants, and policies that validate both row access and update checks. Updates also require a matching SELECT policy. See: https://supabase.com/docs/guides/database/postgres/row-level-security

## 7. Required verification before release

### Database regression tests
- unauthenticated requests cannot read or mutate finance data.
- Member cannot access finance tables by default.
- Admin and Owner access follows the approved permission matrix.
- Per-user deny override beats a role-level allow.
- Unbalanced entry cannot be posted.
- One-sided, zero-value, negative, and duplicate journal lines are rejected.
- Posted journal entry cannot be edited or deleted.
- Reversal creates an equal-and-opposite balanced entry and links to the original.
- Duplicate source posting is rejected.
- Closed period rejects posting.
- Payment allocation cannot over-allocate a payment or invoice.
- Concurrent allocations cannot exceed outstanding balance.
- RLS blocks cross-user or unauthorized mutations even when calling Supabase directly.

### Flutter tests
- account tree validation and duplicate account-code handling.
- journal line calculations and exact decimal rounding.
- draft/post/reverse state transitions.
- invoice totals, tax rounding, and outstanding balances.
- partial/full payment allocation.
- permission-gated routes and actions.
- Arabic/English labels and RTL/LTR layouts.
- loading, empty, validation, network-error, and permission-denied states.

### Release gates
1. Review the schema and permission matrix with the Owner.
2. Generate the migration using the Supabase CLI's `supabase migration new <name>` workflow (do not invent a timestamped migration filename).
3. Review SQL, grants, RLS, RPCs, and rollback implications.
4. Run database regression tests on a non-production branch/project.
5. Run Flutter analyze and tests.
6. Apply to production only after explicit approval; then verify via read-only queries.
7. Deploy only after preview validation and explicit approval.

## 8. Explicitly out of scope for this design-only commit

- No production database migration.
- No production rows or permissions changed.
- No invoices or journal entries seeded.
- No tax rate or statutory invoice format assumed.
- No production deployment or merge to `main`.

## 9. Next implementation sequence

1. Build and test the finance schema/RLS/RPC migration in an isolated Supabase development branch.
2. Add finance repositories and providers.
3. Add Chart of Accounts and Journal Entries screens.
4. Add invoice/expense documents and payment allocation.
5. Add reports and permission-aware navigation.
6. Complete database + Flutter regression suites before release.
