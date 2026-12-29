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

- No role definitions, permission keys, provider, or RLS policy changes. The approved invoice-linkage migration extends the existing invoice RPC only.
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
- Approved invoice lifecycle linkage implemented: migration `20261229193607_link_invoice_to_sales_lifecycle_entities` extends `create_codex_invoice(p_invoice, p_items)` to persist `quotation_id`, `contract_id`, and `project_id` in the same atomic invoice-and-items transaction. The RPC checks the selected client, requires a linked quotation to be accepted and match client/currency, validates project/client consistency, and validates contract/client consistency. When a contract already carries a project or source quotation, the RPC derives those links automatically and rejects conflicting supplied links. A separate `20261229193730_guard_invoice_contract_currency_match` migration adds a private trigger guard to ensure a linked contract's client and currency always match the invoice, including updates. The guard function is `SECURITY DEFINER` with an empty search path and no direct execute grants; the public invoice RPC remains invoker-security and executable only by `authenticated`.
- Invoice creation UI now offers accepted quotations, contracts, and client projects as optional links, filters choices by client/currency, derives project/quotation links from the selected contract, and sends the selected relationship IDs to the RPC. Directory lookup failures leave optional choices unavailable rather than bypassing database validation.
- Invoice cards now display the linked quotation, contract, and project labels when those records are visible. The sales quotation workspace displays the existing linked invoice number and hides the create-invoice action once a non-cancelled invoice exists; the action also rechecks this condition before invoking the RPC.
- The Production unique partial index `client_invoices_one_active_per_quotation_uidx` enforces one non-cancelled invoice per quotation across both invoice-creation RPCs. The sales path's quotation-to-contract relationship is also protected by the unique `client_contracts_source_quotation_uidx` index. These constraints remain the final concurrency-safe protection; UI filtering is only a usability improvement.
- Reversal history now shows its reference and request/review timestamps in addition to reason, amount, and status. The existing reversal review flow still prevents the requester from approving their own request.
- Production verification was read-only after migration: migration version/name recorded; RPC definition includes all three relationship columns; `authenticated` can execute the RPC while `anon` and `PUBLIC` cannot. The invoice/contract uniqueness indexes were inspected read-only. No invoice rows were created or edited for verification.
- Flutter analyze, tests, builds, and visual acceptance on desktop/tablet/mobile are deferred to the final verification stage, as requested. No functional RPC invocation or synthetic invoice was used.
