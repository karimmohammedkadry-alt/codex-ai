# CODEX — Final Completion, Verification & Launch Roadmap

**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Working branch:** `codex/phase1-core-redesign-ai-foundation`  
**Status date:** 2026-12-21

This roadmap replaces the previous eight-stage sequence with five final stages. It does not claim that any stage is complete merely because its checklist has been written.

## Stage 1 — Phase 7 implementation: closed; release checks transferred to Stage 3

<badge>Implementation pass complete</badge>

The deferred Logs UI implementation was completed as the final Phase 7 implementation item. The Production Audit Logs RLS predicate and default role permissions were also checked read-only. Production-domain/CORS confirmation and runtime permission behavior are not claimed complete; they are explicit Stage 3 review items.

- Reconcile the current Production schema, migration ledger, Edge Function versions, grants, RLS, and source branch.
- Complete the deferred Logs work as the final implementation item of this stage, as previously agreed; keep logs restricted to authorized Control Center users and avoid exposing secrets or tokens.
- Close the CORS production-origin check against the actual deployed frontend origin; do not guess the custom domain.
- Re-review outstanding Security Advisor and Attendance Performance Advisor findings and document which are fixed, accepted, or blocked. Do not blindly revoke guarded application RPCs.
- Verify Owner/Admin permission behavior from current production configuration; Member runtime coverage remains unavailable until a legitimate Member account exists or a safe approved verification route is provided.
- Record the user's accepted operational decision: remain on Supabase Free and do not create backups. Backup/restore readiness remains explicitly unverified and is a launch risk, not a completed control.
- No production restore, destructive data operation, paid-plan change, or unapproved production migration.

**Exit evidence:** source and Production inventories agree; Logs final step is reviewed; all remaining operational blockers have a named disposition. This stage cannot be called fully closed while a required production-domain fact or required control remains unknown.

## Stage 2 — Phase 8 source consolidation: closed; device verification transferred to Stage 3

<badge>Source implementation pass complete</badge>

Responsive source passes 1–8 are committed. This closes the current source-editing scope for Phase 8, not visual/device certification. All physical/device and viewport verification is moved into Stage 3.

- Finish the source-level responsive pass across navigation, page headers, metric cards, filters, action rows, tables/lists, dialogs, sheets, forms, and long-content states.
- Confirm Arabic RTL and English LTR behavior throughout the application.
- Confirm light and dark theme contrast, touch target sizing, keyboard/safe-area behavior, and reduced-motion handling.
- Review Desktop, Tablet, and Android layouts at representative viewport sizes.
- Preserve the approved white/light default, black surfaces, electric-blue accent, role-based navigation, and existing business data/integrations.

**Exit evidence:** source review plus later visual/device evidence from Stage 3. Source edits alone do not establish visual completion.

## Stage 3 — Comprehensive review, defect discovery, and test execution

- Establish a read-only inventory of routes, features, permissions, database operations, Edge Functions, integrations, and environment configuration.
- Run formatting, static analysis, dependency checks, and builds for supported targets.
- Run unit, widget, integration, and database/RLS permission tests where a safe test target is available.
- Execute role matrix checks for Owner, Admin, Employee/Member, inactive users, and denied actions.
- Exercise login, session expiry, OAuth callback, content operations, CRM, sales, invoices, projects, tasks, attendance, notifications, and AI permission boundaries.
- Run Desktop, Tablet, and Android smoke checks; verify RTL/LTR, theme, reduced motion, keyboard, and narrow widths.
- Capture every finding with severity, affected area, reproduction steps, expected/actual behavior, and evidence.
- Never use real customer records or production credentials as test fixtures. If safe isolated execution is unavailable, mark the test blocked rather than silently testing Production.

**Exit evidence:** reproducible test report, complete defect register, and explicit list of blocked checks.

## Stage 4 — Resolve all findings and close remaining gaps

- Prioritize defects: critical security/data loss, high functional failures, medium UX/accessibility, then low-priority polish.
- Fix each confirmed issue at its correct layer: UI, state management, API/Edge Function, database/RLS, or configuration.
- Add regression coverage for every fixed defect where feasible.
- Re-run the relevant failed checks and the full regression suite after fixes.
- Reconcile migrations and deployed function versions; prepare release notes and rollback instructions.
- Do not mark a defect fixed until the correction is verified by the relevant test or evidence.

**Exit evidence:** no unresolved release-blocking defects; all remaining accepted issues have explicit owner acceptance and documented impact.

## Stage 5 — Final release and launch

- Obtain explicit launch approval for the exact production actions.
- Confirm final commit, release tag, environment variables, frontend origin/CORS, Supabase migration state, Edge Function versions, permissions, and release notes.
- Confirm operational readiness and the owner's accepted backup/restore risk immediately before release.
- Merge to the production branch and deploy only after explicit approval for each protected action.
- Perform post-deployment smoke checks, monitor service health, and verify login and core workflows without exposing user data.
- Keep rollback steps ready and document the deployed version.

**Exit evidence:** approved production deployment, post-launch verification report, and recorded release version.

## Non-negotiable execution boundaries

- No merge to `main`, Vercel build/deployment, or production launch action without explicit approval for that exact step.
- No separate test environment is to be created unless the owner changes that decision. If a test cannot be run safely without one, report it as blocked.
- Do not run build, analyzer, or tests before Stage 3; they are deliberately grouped in the comprehensive verification stage.
- No paid Supabase upgrade and no backup creation under the current owner decision.
- Preserve existing Social accounts, connections, tokens, and content.
- No Payroll, Leave Management, electronic signature, or standalone Document Center.
- Logs implementation remains deferred to the final implementation item of Stage 1 (the old Phase 7).

## Current status after the Phase 7/8 implementation passes — 2026-12-21

- Stage 1 / previous Phase 7: implementation pass closed, including the deferred Logs UI. Production migration and three Edge Function deployments remain recorded as completed; CORS origin and runtime-role evidence move to Stage 3.
- Stage 2 / previous Phase 8: responsive source pass 8 committed, including audit/system logs, project metrics, sales/social labels, and attendance action rows. Visual/device checks move to Stage 3.
- Stage 3–5 remain the next work. No build, analyzer, automated tests, comprehensive runtime review, defect-fix campaign, merge, or launch has been performed yet.
