# Phase 65 — CODEX UI/UX, Loading and Excel Export

Date: 2026-12-14  
Branch: `feat/non-social-remediation-2026-12-14`  
Pull request: #29 (draft)

## Scope

This phase groups the non-Social remediation work already on the branch with the requested UI/UX and Excel export improvements. It preserves the existing CODEX identity and does not merge to `main`.

## Design consistency — CRAP

The changed surfaces follow the four CRAP principles without introducing a replacement theme:
- **Contrast:** clear navy/white separation, restrained CODEX blue accents, and visible field boundaries.
- **Repetition:** reuse the existing CODEX theme, shared loading skeleton, and one shared Excel sheet formatter.
- **Alignment:** keep the login split layout and workbook columns on consistent grids, respecting RTL/LTR direction.
- **Proximity:** keep each login label adjacent to its field and keep related sales data together in dedicated workbook sheets.

## Implemented in this phase

### Login experience
- Uses the existing vertical hero artwork on wide login layouts and the landscape artwork on compact layouts instead of stretching the same asset across both aspect ratios.
- Requests high-quality image sampling and anti-aliasing when rendering the hero.
- Preserves the embedded CODEX artwork text and avoids duplicating it with a second overlay headline.
- Keeps the existing authentication flow, username/password behavior, language toggle, and theme toggle unchanged.

### Loading experience
- Reuses the shared `CodexLoadingSkeleton` instead of introducing a second loading system.
- Adds a full dashboard skeleton while the initial permission and dashboard data providers are loading.
- Existing clients, tasks, reports, CRM and sales screens already use the shared skeleton in their primary loading states. The dashboard now joins them and uses a full-page skeleton while its initial permission and data requests are pending.

### Excel export
The Clients export now creates a multi-sheet `CODEX_Sales_Contact_Pack.xlsx` workbook modeled on the supplied examples:

1. `قائمة الاتصال` — contact readiness, activity, location, phone, website, source, reason and proposed service.
2. `استكمال البيانات` — missing, incomplete or manually unverified contact details and research tasks.
3. `قاعدة البيانات الكاملة` — the full available CRM/lead record, including status, assignment, source and follow-up fields.
4. `دليل السيلز` — practical handling instructions and verification cautions.
5. `أسعار CODEX` — current stored monthly subscription references and the recorded year-end offer.

Workbook presentation includes dark CODEX headers, readable column widths, wrapped cells, alternating row fills, row heights, frozen header/identity columns, and filterable Excel tables. Unknown source values remain blank; no unsupported contact data is invented. “Not listed” is not converted into “does not exist.” Imported phone numbers remain blocked from WhatsApp until manual verification.

Export audit logging records the workbook schema version, included sheets, and research-row count.

### Existing non-Social security work retained
- Shared server-side Edge Function permission resolver and request/IP hardening remain branch-only.
- Production SQL export-audit permission migration remains applied as previously documented.
- No Edge Function deployment is included in this phase.

## Validation and explicit skips

- No separate Supabase development branch or test project was created, per user instruction.
- No Deno hosted Edge Runtime, isolated Owner/Admin/Member matrix, or disposable-database regression run is claimed.
- No new Flutter analyzer/build/test pass is claimed. The latest head commit CI runs failed: Flutter Verification run 49392379302, Supabase Edge Verification run 49392378718, and Web/Windows build run 49392378428. Job listings were returned, but all step summaries were empty and the jobs exposed no log URLs, so the causes remain unknown.
- No Social code/data/settings were changed.
- No Production Edge Function was deployed.
- No merge to `main` was performed.

## Image resolution limitation

The existing repository hero JPEGs are small source images (the inspected landscape file renders at 320×180). High-quality sampling and correct aspect-ratio selection improve presentation but cannot restore detail absent from the source pixels. A new high-resolution background concept was generated for review, but it has not been committed as an app asset in this phase. Therefore the original image source-resolution issue remains open until a high-resolution asset is added and verified in the repository.

## Release boundary

This phase is a source update on the existing feature branch only. Keep PR #29 in draft until Flutter validation and the explicitly skipped runtime checks are completed in an approved environment. Do not deploy Edge Functions or merge to `main` based on source review alone.
