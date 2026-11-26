# CODEX System — Phase 36: Payments & Expenses

## Delivered
- Added finance domain entities for payments, expenses, and payment methods.
- Added a `FinanceRepository` contract and in-memory `DemoFinanceRepository`; no database or Firebase integration was introduced.
- Added Riverpod finance state/controller with payment and expense totals and per-invoice paid totals.
- Added payment recording against issued/overdue invoices, including validation that prevents zero/negative amounts and overpayment.
- Added automatic transition to `paid` when the invoice is fully settled.
- Added reversal behavior: deleting a payment from a paid invoice reopens it as issued when a balance remains.
- Added expense entry with required title/category and positive-amount validation.
- Added payment and expense lists, delete confirmations, payment-method labels, and a financial summary (collections, expenses, net cash flow).
- Added `/finance` route and navigation entry in the More menu.
- Added repository tests for saving, updating, and deleting finance records.

## Architecture and data behavior
- Phase 36 uses repository interfaces and in-memory demo storage only, as required.
- Finance data is volatile and resets when the application process ends.
- Payment totals are calculated from recorded payments. The UI's net cash flow is total recorded collections minus recorded expenses; it is not an accrual accounting profit calculation.
- Existing invoice totals and historical line-item snapshots remain unchanged.

## Verification
- Source-level review and archive structure checks performed.
- Flutter/Dart SDK availability was checked separately. If unavailable, `flutter analyze`, `flutter test`, app compilation, and APK build are explicitly not claimed.
