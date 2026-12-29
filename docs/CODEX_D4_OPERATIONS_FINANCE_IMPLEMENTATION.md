# CODEX D4 — Operations & Finance redesign

Status: implemented on `design/d4-operations-finance-2026-12-26`
Base: `design/d3-business-hub-2026-12-26`

## Design intent

D4 is a full presentation and information-hierarchy redesign across operational delivery and finance screens. It replaces generic/gradient introductions and dense summary presentation with structured workspace headers, contextual metrics, clearer record cards, and responsive wrapping. The goal is to make delivery status, ownership, deadlines, receivables, payment evidence, and contract state easier to scan.

## Screens updated

- **Projects workspace** — new operations header with live total/active/overdue metrics; project cards now prioritize project identity, status, description, priority, due date, and the action to open the project workspace.
- **Project lifecycle** — replaced the large blue gradient hero with a compact neutral header aligned to the shared design system. Existing phases, task timeline/dependencies, baseline capture, QA, bugs, deployment records, and permission gates remain.
- **Tasks workspace** — new task execution header with total/open/overdue summaries integrated into the header. Removed duplicate summary cards below it. Existing search, status/assignment/priority filters, project/client filters, task create/edit/delete, dependencies, attachments, encrypted offline status queue, and conflict resolution remain.
- **Unified calendar** — new schedule header with all-events/today/selected-day metrics. Existing task/project/content filters, month/week switching, date selection, and event navigation remain.
- **Invoices and collections** — replaced the gradient billing hero and compact KPI cards with a neutral billing workspace header and structured collection metrics. Existing multi-currency totals, invoice drafting, issue/status workflow, PDF sharing, payment recording, receipt attachments, reversal requests/reviews, and permissions remain. Invoice card amounts now consistently show two decimal places and repeat the currency for total, paid, and outstanding values. Reversal requests now pass a stable idempotency key to the database RPC and retain it after an uncertain network result so retrying identical details resolves to the original request.
- **Client contracts** — replaced the gradient agreements hero, redesigned contract metrics and cards, and clarified contract number/value, client identity, status, documents, and linked project actions. Existing document access, status transitions, and create-project-from-contract action remain.
- **Finance operations** — redesigned shared finance KPI cards. Existing payment/expense creation and management, payment status actions, financial export permission requirements, project financials, and subscription panels remain. Payment and expense amount/action rows now wrap within a bounded width on narrow screens instead of forcing a horizontal overflow.
- **Localization** — added English translations for the new Operations & Finance page hierarchy and labels.

## Preserved scope

- No Supabase schema, migration, RLS, RPC, provider, repository, or business-rule changes.
- No role definitions or permission keys changed.
- No social module, login, or app-shell changes.
- No data was created, edited, or deleted.
- No merge, pull request, or Vercel deployment.

## Validation

- Read the current D3 source before editing and created D4 from that exact branch head.
- Verified source anchors before replacing the targeted presentation widgets.
- Re-fetched changed files and checked that key task offline/sync behavior, project lifecycle tabs, calendar event navigation, invoice receipt/reversal flows, contract document/status/project actions, and finance actions remain referenced.
- Targeted source review confirmed the redesigned page anchors, retained business actions, responsive finance row wrapping, consistent invoice amount formatting, stable reversal-request idempotency wiring, and absence of database/migration changes.
- Read-only Production metadata review confirmed the payment-receipts bucket is private, limited to PDF/JPEG/PNG and 10 MiB; Storage insert/select policies require an active account and finance permissions, with payment-folder ownership checks. Receipt metadata has insert/read policies only, and storage deletion is restricted to unreferenced objects. Project-payment ledger trigger allows only pending-to-paid/void transitions and blocks hard deletion or edits to payment details. These checks were metadata/function-definition reviews only; no live receipt/payment operations were performed.
- Finance Excel export now includes a dedicated `Payment Reversals` sheet, with request/review metadata, amount, currency, target, reason, and status; export audit metadata includes the reversal table and the total exported row count includes reversal records.
- Invoice collection history now displays each payment's explicit paid/pending/void status and formats its amount to two decimal places with the currency, avoiding ambiguity when a linked payment is not yet settled.
- Read-only review confirmed dashboard paid collections are net of completed reversal entries and all finance summaries are grouped by currency without cross-currency addition. This was a source/function-definition review, not a live data reconciliation.
- Remaining invoice lifecycle gap: the current invoice dialog and `create_codex_invoice(p_invoice, p_items)` RPC create invoices with client, currency, dates, totals, and line items, but do not accept or persist `quotation_id`, `contract_id`, or `project_id`, although the invoice table has those relationship columns and integrity guards. Do not present this linkage as implemented. Closing this gap requires a separately approved Production RPC/database change and a corresponding UI flow.
- Flutter analyze, tests, builds, and visual acceptance on desktop/tablet/mobile are deferred to the final verification stage, as requested.
