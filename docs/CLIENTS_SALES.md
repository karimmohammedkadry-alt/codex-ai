# Clients and Sales — Stage 3

This document records the source-level implementation and review for the Clients, CRM, and Sales workspaces.

## Client directory and profiles
- Client list visibility and archived-client visibility are gated by the effective access policy; Supabase RLS remains the final enforcement boundary.
- Client assignment enrichment is only requested when the account can view the employee directory or assign clients.
- Client export audit metadata reflects the active/archived filter actually selected by the user.
- Client profile actions preserve the imported-lead phone verification guard before opening WhatsApp.
- Client create/edit forms prevent duplicate submissions, require a usable phone number (except imported leads whose number is intentionally pending verification), and validate optional email addresses.
- Archive and restore remain soft-state operations; no client, invoice, contract, or activity history is deleted.

## CRM timeline
- CRM activity loading can continue if supplementary Sales timeline access or client-directory enrichment is unavailable.
- CRM refresh uses a quiet refresh path so the existing timeline remains visible while data is reloaded.
- Activity creation, completion, and deletion controls are permission-gated in the UI; database RLS remains authoritative.
- Sales-origin activities are read-only from the CRM timeline to avoid writing or deleting records through the wrong module.
- Activity type filter labels are passed through localization.

## Sales pipeline and quotations
- Pipeline refresh keeps the last successful snapshot visible and uses a slim progress indicator.
- Create actions use the cached snapshot when available and handle initial-load failures without an unhandled future error.
- Pipeline labels, stage labels, quote statuses, and metrics use localization lookup.
- Opportunity stage/owner changes and quotation status changes are permission-checked before calling their database RPCs.
- Quotation creation, contract creation, and invoice creation continue to use the existing atomic database RPC workflows.
- Opportunity activity history now preserves its previous data during refresh, checks `viewSales` before loading, and retains a retry path if initial loading fails.

## Source review checks
- Reviewed client repository paging, create/update semantics, archive/restore behavior, and client provider visibility rules.
- Reviewed CRM repository create/update/delete routing and CRM permission gating.
- Reviewed Sales opportunity, quotation, contract, invoice, and activity action permission checks.
- Reviewed refresh behavior and form validation changes in the touched files.

## Validation limits
- This is a source review only. Flutter format/analyze, automated tests, device/emulator checks, and visual QA are intentionally deferred to Stage 8.
- No test environment was created.
- No manual Vercel deployment was initiated. The branch's automatic Vercel integration checks reported `Deployment rate limited — retry in 24 hours` for `codex-ai` and `codex-system`; no successful deployment was recorded.
- No merge to the default branch was performed.
