# Phase 38 — Advanced Dashboard & Reports

## Scope delivered
- Reworked the reports screen into an advanced business dashboard.
- Added period filters: all time, 30 days, 90 days, and one year.
- Aggregated current repository data from clients, sales, tasks, invoices, payments, expenses, inventory, products, and CRM activities.
- Added financial KPIs: collected payments, expenses, net cash flow, and invoice outstanding totals.
- Added sales and invoice status summaries, customer/CRM indicators, stock alerts, and task status metrics.
- Added expense totals grouped by category.
- Expanded CSV clipboard export to include cross-module indicators.
- Added/updated unit tests for report source models, inventory alert state, and invoice total calculations.

## Architecture and data policy
- The report page reads through the existing repository providers.
- Client, sales, and task providers are pinned to their in-memory Demo repositories until Phase 40; this prevents the inherited Firebase-ready switch from activating Firestore before the planned integration phase.
- No Firebase/Firestore integration, database schema, or persistent storage was added in this phase.
- Existing demo repositories remain in-memory; their data may reset when the application process ends.

## Limitations
- CSV is copied to the clipboard; it is not a downloaded file.
- No PDF export, scheduled reports, or server-side analytics were added.
- Date filters are applied to each record type using its relevant date field.
- Outstanding invoice amount subtracts all recorded payments linked to each issued/overdue invoice.

## Verification
- Added tests in `test/reports_module_test.dart`.
- Flutter test/analyze/build commands were not run in this environment; do not treat the tests or APK build as verified.
