# CODEX System — Phase 35: Invoices

## Delivered
- Invoice domain model with immutable line-item price snapshots.
- Invoice repository contract and in-memory demo implementation.
- Riverpod controller/provider.
- Invoice list, preview, totals, due-date display and overdue indication.
- Create invoice from a sent or accepted quotation.
- Draft → issued → paid transitions, plus draft cancellation and deletion.
- Navigation route `/invoices` and More-menu entry.
- Calculation/status tests authored.

## Scope and limitations
- This phase introduces no Firebase or database integration.
- Demo repository is in-memory; invoices reset when the app process restarts.
- Creating an invoice copies quotation line names, quantities and prices at that time.
- Payment recording, partial payments, receipts, PDF export, email delivery, invoice numbering service and accounting synchronization remain outside this phase (planned for later phases).
- Overdue is derived from due date for issued invoices; no scheduled background job is included.

## Verification
- Static source/YAML/archive checks performed where possible.
- Flutter/Dart SDK was not available in the execution environment; `flutter analyze`, `flutter test`, compilation and APK build were not run.
