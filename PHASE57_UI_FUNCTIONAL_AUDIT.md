# PHASE 57 — CODEX UI and Functional Audit

Date: 2026-12-11  
Branch: `feat/full-audit-remediation-dec-2026`  
Base PR: #23  
Scope: static source review of every routed feature page, route/access mapping, shared theme, and existing test inventory.

## Audit standard

Use CRAP consistently:
- **Contrast:** one clear primary action, readable text, restrained status colors, visible focus/selected/error states.
- **Repetition:** reuse the existing CODEX palette, typography, card, input, button, and navigation patterns rather than introducing new page-specific styles.
- **Alignment:** consistent page gutters, content width, section starts, form columns, and table alignment.
- **Proximity:** keep page title/actions together; group filters with the table they control; group related metrics and actions.

The app already has a central `CodexTheme` applied by `CodexApp`, plus a shared `CodexWorkspaceBackground`. Those are existing foundations and must be reused, not recreated. Several feature pages still contain local visual treatments and duplicated hero/header colors; a full page-by-page CRAP migration remains unfinished.

## Page inventory

All 35 feature page files were fetched and reviewed for routing, data access, actions, permissions, empty/error/loading states, and obvious placeholders. This was a source review, not a live signed-in end-to-end test.

| Area | Page(s) | Source review |
|---|---|---|
| Public/auth | Landing, Login | Landing route exists; login retains authentication flow. Startup now releases the UI after a bounded Supabase initialization attempt. |
| Workspace | Home dashboard | Reads client, task, CRM and permission-scoped finance data; loading/error/empty states are present. |
| Clients | Client list, form, details | CRUD/edit route, assignment flow, imported lead metadata, and activity timeline are present in source. |
| CRM | CRM activities | CRM page and activity flows exist; repository/module test is present but includes a demo repository test, not a live Supabase test. |
| Sales | Pipeline, sales activity | Data-backed opportunity/activity views and contact directory usage are present. |
| Delivery | Projects, project lifecycle, tasks, knowledge base | Project/task/knowledge flows are present; task module test exists, but page-level integration coverage is incomplete. |
| Finance | ERP, invoices, contracts | Finance panels, invoice/payment workflows, and contract/signature metadata flows are present. Signature tracking is metadata/evidence only, not certified electronic signing. |
| Team | Chat, attendance, targets, users | Chat history/read receipts and attachment UI exist; attendance corrections and target/user screens exist. Attachment storage depends on the pending migration. |
| Social | Hub, account dashboard, content, campaigns, analytics | Account, content calendar, campaign and manual metric workflows exist. There is no automatic publishing to social platforms in the current implementation. |
| Administration | Settings, Excel import training, profile, reports, notifications, audit logs, infrastructure, integrations, automation, AI | Screens and data-backed actions exist. Some external/secret-dependent features require their backend configuration and deployment. |

## Existing test coverage

Existing test files cover access policy, app shell navigation, login/smoke rendering, client module, core foundation, CRM domain/repository, home dashboard, notifications, profile, reports, settings defaults, tasks domain, UUID, and a widget smoke test.

Feature-specific UI/integration tests are still missing or insufficient for: AI assistant, attendance, audit logs, automation, chat, contracts, ERP/finance, infrastructure, API integrations, invoices, knowledge base, landing page, project lifecycle/projects, sales pipeline/activity, social hub/accounts/content/campaigns/analytics, employee targets, user management, and the Excel import workflow. Existing unit tests do not prove that live Supabase policies, Edge Functions, Storage, or external providers work end-to-end.

## Confirmed implementation boundaries (do not mislabel as complete)

- **AI assistant:** requires the `GEMINI_API_KEY` Edge Function secret; approved actions use a separate execution RPC.
- **Chat attachments:** code and a private-storage migration are included in PR #23; the migration has not been applied to production.
- **API integrations:** connection/health checks and a manual webhook test exist. Automatic dispatch of business events to external webhooks is not implemented.
- **Social:** content scheduling/status tracking and manual analytics entry exist; direct automatic publishing and platform OAuth/API synchronization are not implemented.
- **Contracts:** signature status and provider-reference metadata are tracked; this is not a legally certified e-signature service.
- **Excel import:** local dry-run preserved 264 leads; no live workbook import has been performed.
- **Database rollout:** PR #23 migrations and Edge Function changes remain un-applied/undeployed to production.

## Changes made in this phase

- Fixed navigation grouping so a role does not see empty group headings when every destination in that group is denied.
- Applied the same permission-aware visibility behavior to desktop sidebar groups and the mobile “More” sheet.
- Hid the desktop Home item if the policy explicitly denies Home.
- Added a widget test for a restricted member policy to prevent empty navigation groups from returning.

## Remaining work (only where not already implemented)

1. Complete CRAP alignment across all page layouts by reusing the existing theme and extracting only genuinely duplicated page-level components.
2. Add feature-level widget/repository tests for the modules listed above; prioritize Chat, Invoices/Finance, Projects, Sales, Social, Automation, and Integrations.
3. Run authenticated end-to-end tests against a staging Supabase project after applying the pending migrations there.
4. Validate Web and Windows builds, then manually verify responsive layouts, keyboard/focus behavior, Arabic RTL and English LTR.
5. Treat automatic social publishing, automatic external webhook dispatch, and certified e-signatures as separate future capabilities, not as already-working features.

## Verification status

- Source inventory: completed for all 35 page files.
- New navigation permission test: added; execution is pending CI.
- Latest GitHub Actions runs were re-queued after failing before runner steps. Their rerun results must be checked before claiming tests/builds passed.
- No production merge, deployment, migration application, or production data change was performed.
