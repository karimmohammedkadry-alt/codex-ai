# CODEX — Project Profitability Data Model Proposal

**Status:** Design proposal only — not a migration  
**Branch:** `audit/migration-reconciliation-2026-12-15`  
**Live project:** `oogqvkespiaevnmuvozb`

## 1. Why the current schema is insufficient

The live schema has:
- `project_financials`: one row per project with contract amount, estimated cost, actual cost, currency and payment terms.
- `client_invoices`: issued invoice values, paid amount, status and optional project reference.
- `client_payments`: payment records with optional project and invoice references, amount, currency and status.
- `operational_expenses`: company expenses, but no project reference or allocation relation.

Consequently, the application can show a project-level manually entered `actual_cost`, but it cannot prove how that value ties to expense transactions. Adding a simple project foreign key and summing both sources would risk double-counting.

## 2. Accounting definitions to keep separate

| Metric | Proposed source | Meaning |
|---|---|---|
| Contracted value | `project_financials.contract_amount` | Signed/approved commercial value, not cash |
| Issued invoice value | Non-draft, non-cancelled project invoices | Amount billed to the client |
| Collected cash | Paid payment ledger rows | Cash received, independent of invoice issue date |
| Open receivable | Issued invoice total minus applied payments | Amount still due from client |
| Approved budget | Versioned project budget | Planned cost ceiling |
| Direct project cost | Project-attributed expense transactions | Costs directly incurred for this project |
| Allocated overhead | Explicit allocation rows | Shared company costs apportioned to projects |
| Actual project cost | Direct costs plus approved overhead allocations | Derived total; must not be independently double-entered |
| Forecast cost | Actual cost plus remaining forecast | Estimate at completion |
| Project margin | Collected or recognized revenue less actual cost | Must state which revenue basis is being used |

Do not combine contracted value, invoiced value and collected cash into one "revenue" figure. They answer different questions.

## 3. Proposed ledger direction

Prefer one source expense record with optional project attribution and a separate allocation ledger for shared costs.

### Direct expenses
Extend the existing expense record or add a linked project-cost relation so that a direct expense is recorded once and linked to one project. Preserve the original company expense record as the accounting source.

### Shared overhead
Add an allocation relation referencing the source expense and the target project. Store the allocated amount and currency (or an immutable base-currency snapshot), the allocation percentage/method, approval actor, and effective period. Enforce that total allocations against one source expense cannot exceed the source amount.

### Payments
Treat `client_payments` as the cash ledger. Invoice-linked payment rows must reconcile to `client_invoices.paid_amount`; the invoice field is a cached balance/summary, not a second cash event. A payment must be counted once even if it has both invoice and project references.

### Budgets and revisions
Preserve each approved budget revision with author, timestamp, reason, currency and line items. Do not overwrite the only record of a previously approved budget. Store planned cost categories and forecasts separately from actual expenses.

## 4. Currency rules

- Never sum different currencies directly.
- Preserve the transaction currency and original amount.
- If CODEX wants consolidated EGP reporting, store the applied exchange rate, rate date/source and converted base amount at transaction/allocation time.
- Do not silently recalculate historic values using today's exchange rate.
- Project budget currency and actual-cost reporting currency must be explicit.

## 5. Required invariants and tests

1. Every project cost source is counted once.
2. Shared allocations cannot exceed the source expense amount.
3. Reversals/voids preserve audit history and do not erase original transactions.
4. Invoice-linked payments reconcile to invoice paid totals.
5. Cancelled invoices with collections are blocked until a refund/reversal flow exists.
6. Currency totals are grouped or converted with a recorded rate.
7. Budget revisions are append-only and attributable.
8. Project and expense RLS must prevent cross-project/cross-client data leakage.
9. Owner/Admin/Member and individual permission overrides are tested.
10. Deleting a project must not silently destroy accounting history; choose restrict/archive semantics before implementation.

## 6. Open decisions before schema implementation

- Is the primary profitability view based on invoiced revenue or collected cash?
- Are staff salaries and contractor payments allocated to projects?
- Which overhead categories are allocable, and by what method?
- Which currency is the company reporting/base currency?
- Can a single expense be split across multiple projects?
- Who can approve budget changes and overhead allocations?
- Should project deletion be blocked after financial activity exists?

## 7. Safety status

This document is a design proposal. No live schema, data, permissions, finance settings, or Production deployment was changed. The live finance tables were empty at the time of the read-only review, so runtime reconciliation against real transaction history remains unverified.
