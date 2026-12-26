# CODEX D3 — Business Hub redesign

Status: implemented on `design/d3-business-hub-2026-12-26`
Base: `design/d2-workspace-dashboard-2026-12-26` at `79fcdd505ba70f6976d693c898a6eaf4e2c6ec5c`

## Design intent

D3 is a presentation and information-architecture redesign of the Business Hub. It is not a color-only refresh. The page hierarchy now foregrounds customer identity, relationship status, ownership, next action, pipeline progress, and commercial value.

## Screens updated

- **Clients directory** — replaced the generic page intro and repeated KPI row with a dedicated customer-directory header, concise operational metrics, and redesigned customer cards. Cards prioritize identity, company, sector/location, relationship status, assigned owner, source, and direct contact actions. Search now has a functional clear affordance.
- **Client profile** — replaced the oversized blue gradient hero with a neutral profile identity panel consistent with the white/electric-blue design system. Existing contact details, imported-lead verification, assignment history, CRM/sales/task timeline, WhatsApp templates, archive/restore, and edit actions remain in place.
- **Client create/edit** — replaced the gradient form banner with a compact profile-oriented header using shared design tokens. Existing fields, validation, follow-up date, save flow, and record-preservation behavior remain.
- **CRM workspace** — rebuilt the page introduction and KPI visual hierarchy around relationship activity, pending follow-ups, and overdue work. Existing search, type filters, mine/pending/overdue filters, activity creation, completion, deletion policy, and activity records remain.
- **Sales pipeline** — rebuilt the workspace intro, metric cards, opportunity cards, probability/progress display, ownership and stage controls, and quotation cards. Existing opportunity stage transitions, owner assignment, activity history, quotation status workflow, contract creation, and invoice creation actions remain permission-gated.

## Preserved scope

- No database schema, migration, RLS, Supabase RPC, provider, repository, or business-rule changes.
- No changes to role definitions or permission keys.
- No social module changes.
- No login or app-shell changes.
- No merge, pull request, or Vercel deployment.

## Validation

- Repository source was inspected before editing.
- Targeted source anchors were checked before each replacement.
- Changed files and import dependencies were re-fetched from the D3 branch after updates.
- Flutter analyze, automated tests, builds, and desktop/tablet/mobile visual acceptance are intentionally deferred to the final verification stage.
