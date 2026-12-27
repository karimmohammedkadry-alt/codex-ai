# CODEX Phase 1 — Unified Branch Reconciliation & Consolidation

Date: 2026-12-27
Repository: karimmohammedkadry-alt/codex-ai
Working branch: codex/unified-mainline-phase1-2026-12-27
Source baseline: design/d9-visual-update-center-2026-12-26
Target: a reviewed unified development line; `main` remains untouched.

## 1. Branch safety and ancestry findings

- Created the unified working branch from the D9 design branch. This preserves the current D9 baseline and keeps the work isolated from `main`.
- GitHub compare reports D9 vs `main`: diverged, D9 ahead by 2,242 and behind by 3, with merge base `f41495732230497c4c1e45ed1b0b14d53cadec82`. The compare API file list is capped; the ahead count is not a count of unique product features.
- `phase56-integrated-main` vs `main`: diverged, 123 ahead and 189 behind, merge base `f1a6b834d2ffd2d36e77ede666f200b3f11f8ad2`.
- D9 vs `phase56-integrated-main`: diverged, phase56 is 123 commits ahead and 2,428 behind D9 from the shared merge base. Compare reports 68 changed files, including app shell/router/access policy and sales, AI, chat, integrations, knowledge, audit, infrastructure and Social UI.
- The older phase56 branch must not be merged wholesale into D9. Its own final audit records a materially older schema snapshot (62 tables / 62 RLS) while newer D9 phase-1 documentation records 86 public tables and later phase-1 completion documentation records 89. Treat its 68-file delta as a selective review list, not a merge instruction.
- `codex/phase1-core-redesign-ai-foundation` is an ancestor of D9 (compare reports it is behind D9 by 338 commits, with no changed files when comparing that branch to D9). Its completed feature work is therefore already represented in the D9 ancestry; do not cherry-pick it again.
- No merge, force push, main-branch update, Production database write, Vercel deployment, or backup deletion was performed.

## 2. Current navigation and route inventory (source verified)

The current GoRouter uses a single ShellRoute and retains dedicated routes for feature pages and detail flows:

- Home: `/home`
- Business: `/business-center` with nested Clients (+ new/detail/edit), CRM, Sales and Contracts. Legacy Business invoice links redirect to Finance.
- Operations: `/operations-center` with nested Projects (+ lifecycle), Tasks and Calendar. Knowledge and Automation are no longer duplicated here; their canonical home is AI Center.
- Finance: `/finance-center` with the finance overview and nested Invoices/Reports.
- AI: `/ai-center` with Assistant, Agents & Runs, Automation, Knowledge and Integrations.
- Social: `/social` (+ account detail); SocialHubPage already composes Accounts, Content, Campaigns and Analytics tabs.
- People: `/people-center` with Users, Chat, Attendance (+ shifts) and Targets.
- Control: `/control-center` with Monitoring, Reports, Approvals, Audit and Settings (+ Owner-only System Logs and permission-gated Excel training).
- Shared utilities remain Notifications and Profile.

The desktop sidebar already groups most of these routes into Business, Operations, Team, Social and Control sections. Mobile exposes a reduced bottom bar and a More sheet with the same groups. At the D9 baseline, these were navigation groups only and there was no real Overview route for each center. The implementation checkpoint below now adds canonical center roots, nested child routes and persistent internal navigation for Business, Operations, People, Finance, AI and Control. Social retains its existing tabbed workspace.

## 3. Functional consolidation rules

1. Preserve every existing route as a compatibility route until all in-app links, notifications, deep links and permissions are migrated.
2. Use one canonical center shell per major hub. The center root must open a working Overview dashboard, not an intermediate page of launch cards.
3. Put secondary page navigation inside that center shell (desktop secondary sidebar/tabs; mobile scrollable tabs or an in-center menu).
4. Keep child screens distinct and reuse their current repositories/providers/RPCs; do not combine unrelated screens into a single giant widget.
5. A shared workflow may have one canonical action/service, while multiple screens can link to it. Do not duplicate business writes.
6. Keep finance as a distinct internal center/section with invoices, payments, expenses, receipts and refunds; do not bury all finance functionality in a generic ERP dashboard.
7. Treat AI Center as a first-class internal center with Overview, Assistant, Agents, Runs, Automation, Knowledge, Integrations and Settings. Preserve current AI Agent console/runtime boundaries and permissions.
8. Preserve existing role/department/per-user permission model. Client navigation checks are hints only; Supabase RLS and guarded RPC/Edge Function authorization remain authoritative.
9. Keep social OAuth connections, token vault references, account IDs, posts, campaigns and metrics intact. Do not recreate or reseed Social records.
10. Keep excluded functionality excluded: no Leave Management, no electronic signature workflow, no Payroll, no Help Center/About pages unless separately requested.

## 4. Existing source components to reuse

| Area | Existing source | Consolidation direction |
|---|---|---|
| Clients / CRM | clients page, details/form, repository/providers; CRM page/repository/providers | Business Center: shared client identity and lifecycle; preserve detail/edit routes |
| Sales | sales pipeline, sales activity, quotations/contract/invoice schema | Business Center: shared opportunity and quote workflow; do not create parallel lead/client entities |
| Projects / Tasks | projects page/lifecycle, tasks page/repository/providers/model, calendar | Operations Center: project workspace + task/timeline/calendar views; preserve project/task IDs |
| Finance | ERP page/finance panels, invoices page, payment/expense tables and RPCs | Finance Center: one finance data contract and clear invoices/collections/expenses views |
| People | users page/repository, attendance/shifts, targets, chat | People Center: employee profile, role authority, specialty, department and per-user overrides remain distinct concepts |
| AI | assistant page, agent console/memory dialogs, AI operations panel, automation, knowledge, integrations | AI Center: keep separate views and runtime tools, no fake combined assistant |
| Social | SocialHubPage + account dashboard/content/campaigns/analytics | Preserve existing tabbed workspace; add deep links only where permission-safe |
| Control | reports, monitoring, audit, approvals, settings, logs | Control Center: owner-only logs stay under Settings; shared profile/notifications remain global utilities |

## 5. Permission and data-contract safeguards

- Existing access policy maps route families to the current permission catalog. Any new hub root/subroute must map to the correct existing permission(s) before routing is enabled.
- Existing roles are Owner/Admin/Member. Employee specialty (Sales/Marketing/Media/etc.) and department must not be conflated with account authority.
- Existing RBAC structures include roles, permissions, role_permissions, user_permission_overrides, department_permissions and app_users. Do not introduce a parallel permission engine.
- Existing app_users/firebase_uid and related helper names are legacy identity dependencies. Do not rename/drop them as part of page consolidation.
- Department is currently represented by text fields/department keys; no new normalized departments table is assumed.
- Existing clients, tasks, projects, invoices, payments, contracts, social accounts/posts/campaigns and AI tables are canonical starting points. No destructive schema change is justified by a UI merge.
- No Production migrations are included in this phase. Any future schema gap must be separately documented and separately approved before Production application.

## 6. Phase 56 selective integration review queue

The 68-file compare delta requires per-file review before any cherry-pick or manual port. Priority source areas:
- `lib/app/app_shell.dart`, `lib/core/router/app_router.dart`, `lib/core/security/access_policy.dart`: navigation and route/permission conflict risk.
- `lib/features/ai/presentation/ai_assistant_page.dart`: assistant behavior and current D9 runtime compatibility.
- `lib/features/chat/presentation/chat_page.dart`: message/file behavior and storage/RLS assumptions.
- `lib/features/integrations/presentation/integrations_page.dart`: OAuth/provider configuration and permissions.
- `lib/features/knowledge/presentation/knowledge_base_page.dart`: review lifecycle and protected state transitions.
- `lib/features/sales/presentation/sales_activity_page.dart` and `sales_pipeline_page.dart`: activity and pipeline behavior.
- Social content/campaign/analytics screens: compare against the D9 tabbed Social Hub before porting.
- Audit/infrastructure screens: compare current policy checks and live schema assumptions.

Do not import older migration histories or older schema counts from phase56 into the unified branch. Any source behavior not present in D9 must be isolated, reviewed, and ported without reverting newer migrations or security fixes.

## 7. Implementation checkpoint — persistent hub navigation

A source change has now been committed to `lib/app/app_shell.dart` on the unified branch:

- Added a persistent, permission-filtered secondary navigation strip inside the workspace for Business, Operations, Team and Control route families.
- The strip appears consistently in desktop, tablet and phone shell layouts.
- It links existing screens rather than replacing them, preserving existing feature route paths and deep-link compatibility.
- Business navigation reuses Clients, CRM, Sales and Contracts; invoicing is owned by Finance.
- Operations navigation reuses Projects, Tasks and Calendar; AI Knowledge and Automation are owned by AI Center.
- Finance owns the finance dashboard and invoice collection; global Reports is owned by Control Center to avoid exposing the same ReportsPage in two hubs.
- Team navigation reuses Users, Attendance, Targets and Chat.
- Control navigation exposes Control Overview, Reports, Monitoring, Approvals, Audit and Settings; Finance and AI destinations remain exclusively in their owning centers.
- Social remains on its existing integrated tabbed workspace; it already has Accounts, Content, Campaigns and Analytics inside the Social Hub.
- The primary destination paths were deliberately kept permission-compatible. A full Overview route for every center is still outstanding; the current strip is the first structural step, not a claim that all centers now have complete Overview dashboards.

Source review after the change confirmed three insertion points (desktop, tablet, phone), the new navigation widget, the existing route-permission checks, and nested-detail selected-state handling. The follow-up fix avoids duplicate Overview tabs and preserves the existing permission-safe primary destinations. Relevant commits: `507c6bb2`, `48d6346b`, `09d0aa2a`, `3720d7b0`. No Flutter analyzer/build/test was run. The latest commit has no new GitHub Actions push run because the existing workflows are scoped to other branches. The commit's visible Vercel status checks are inherited failure statuses pointing to the previously reached Vercel build-rate limit; no Vercel build/deploy was triggered by this branch.

## 8. Visual system and app identity checkpoint (CRAP)

The visual pass now follows the four CRAP principles:

- Contrast: light/dark text, muted labels, borders, active navigation and primary actions use separate roles. Dark mode uses high-contrast foregrounds rather than dim gray text.
- Repetition: shared spacing, radius, sidebar, icon and state-color tokens remain centralized in `CodexColors` / `CodexTheme`; existing pages continue using Material Icons from the Flutter icon set.
- Alignment: the shared workspace shell keeps navigation and content in predictable regions; in-center navigation uses consistent chip height, icon sizing and spacing.
- Proximity: center navigation groups only related destinations and preserves the distinct child pages instead of merging unrelated workflows into one screen.

Implemented:
- Replaced the near-black dark canvas with a layered charcoal / blue-gray palette: canvas `#182334`, surfaces `#202E42`, elevated surfaces `#27384F`, borders `#3B506B`.
- Coordinated accents: soft blue `#78B7FF`, cyan `#55C4D8`, clear foreground `#F1F6FD`, secondary text `#B5C3D5`.
- Updated the shared desktop sidebar from near-black to deep blue-gray with matching border, selected and text colors.
- Added a matching CODEX geometric launcher identity across Android adaptive/vector resources, the Android density PNG fallback, Windows `app_icon.ico`, and the web SVG favicon/startup mark. Android app label, Windows window title/product metadata, and web page/startup title now display CODEX. The app ID remains `com.codex.system`.
- Verified by source inspection that the shell already uses a broad set of Material icons (152 icon references in `app_shell.dart`) and the hub secondary navigation includes a relevant icon for each destination. No third-party icon dependency was added.

Visual verification is still pending a real Flutter build and screenshots on light/dark modes and different screen sizes. Existing screens may contain hard-coded colors outside the shared theme; these need a page-by-page audit before claiming full theme consistency. The shell navigation currently has 152 Material icon references, and the hub secondary-navigation chips now apply explicit selected/unselected icon and label colors, border, spacing and shape for a more consistent hierarchy.

## 9. Implementation checkpoint — full center entry and nested navigation

Added a real center Overview route and child-route structure on the unified branch:

- Business Center: `/business-center`, with nested Clients (including new/detail/edit), CRM, Sales and Contracts. The old nested Business invoice route redirects to Finance.
- Operations Center: `/operations-center`, with nested Projects (including lifecycle), Tasks and Calendar. Old Operations Knowledge/Automation paths redirect to AI Center.
- People Center: `/people-center`, with nested Users, Chat, Attendance (including shifts) and Targets.
- Finance Center: `/finance-center`, with the finance overview and nested Invoices. The old Finance Reports route redirects to Control Center Reports.
- AI Center: `/ai-center`, with nested Assistant, Agents & Runs, Automation, Knowledge and Integrations.
- Control Center: `/control-center`, with nested Monitoring, Reports, Approvals, Audit and Settings. Owner-only System Logs and permission-gated Excel training are nested under Control Center Settings.
- Social remains its existing full tabbed workspace; no redundant launch/picker screen was added.

Each Overview now opens directly as a center workspace. Child pages remain distinct Flutter pages but use nested routes, so the in-center navigation stays in context. Old top-level routes remain as compatibility routes for saved links, notifications and existing callers.

The Overview pages display permission-filtered shortcuts. Business and Operations also show live summary values through existing client, CRM, task and project providers. Business invoicing is routed to Finance, while Knowledge Base and Automation have one canonical home in AI Center; duplicate Operations routes redirect to their AI Center equivalents. Finance opens directly on the existing ERP/finance dashboard as its Overview. Its duplicate project-list query and project connectivity KPIs were removed so project execution remains owned by Operations Center; project financial summaries remain in Finance. AI Center shows the existing live AI operations panel. No sample or invented KPI values were introduced. The AI Agents & Runs page reuses the existing protected agent console and run-history implementation rather than creating a parallel runtime. The AI summary is loaded once at the center root; the child page does not repeat the same metrics query.

Permission checks were added for every center root and nested child route. Client creation/edit keeps its stricter manage/update-assigned checks. Control Center system logs remain Owner-only; nested Excel training retains the existing manage-settings/import-clients permission. Supabase RLS remains authoritative.

## 10. Phase 56 selective source review

Reviewed the 68-file compare list and spot-checked the highest-impact source areas before considering any port:
- Current D9 AI Assistant, Chat, Knowledge, Integrations, Social and Employee Targets implementations are materially longer than their Phase 56 counterparts in the inspected files. The D9 versions retain later UX/permission/flow handling; importing the older versions would be a regression.
- The Phase 56 Sales Activity, Social Content/Campaigns/Analytics and Employee Targets files are present in D9 already, with the D9 copies larger than the older Phase 56 versions.
- The inspected Phase 56 migrations for Sales Activity, Employee Target reviews, Automation event queue, API secret handling and Audit hardening are byte-identical to the D9 copies. They do not need to be re-added.
- Phase 56 Social Hub and navigation changes are not wholesale-imported; D9 already has the integrated Social workspace and newer shell/access logic.
- This is a selective source and migration review, not a claim that all 68 files have been individually function-tested. No older schema snapshot or migration history was copied over D9.

## 11. Verification status and exit gate

Completed in this checkpoint:
- Unified branch created from D9; `main` remains untouched.
- Main/D9/phase56/phase1 ancestry comparisons reviewed.
- Current shell, router, access policy and major feature-page sources reviewed.
- Six canonical center roots and their permission-filtered Overview pages added.
- Nested center routes added for business, operations, people, finance, AI and control modules.
- Existing detail flows retained under nested routes where applicable; old top-level routes remain available for compatibility.
- Persistent in-center navigation added to desktop, tablet and phone shell layouts.
- More-menu, desktop-sidebar utilities and workspace search destinations now use canonical nested center routes instead of opening duplicate legacy top-level pages.
- Workspace titles and active navigation state recognize nested center routes; old direct links remain compatible through explicit redirects.
- Legacy top-level Clients, CRM, Sales, Contracts, Tasks, Calendar, Projects (+ lifecycle), Chat, Attendance (+ shifts), Targets, Audit, Approvals, Infrastructure, Settings (+ Owner-only System Logs and Excel import), and the previously handled AI/Finance/Reports URLs now redirect to their canonical center routes.
- The internal center navigation and label-to-route actions now navigate directly to canonical nested URLs; legacy route aliases are no longer used as navigation destinations.
- Notification deep links for clients, sales/quotes, contracts, invoices and project lifecycle now open inside their owning centers.
- Operations Center root access also accounts for users whose only eligible Operations entry is the shared calendar through Social permissions, preventing an otherwise-valid calendar permission from being blocked at the parent route.
- Shell page transitions remain short and motion-aware (reduced-motion preference is respected); navigation taps use the existing optional system click feedback.
- AccessPolicy center-root checks now match the actual ownership of pages: Finance is not implicitly included in Business, and AI Knowledge/Automation are not implicitly included in Operations.
- Duplicate Knowledge Base/Automation navigation was removed from Operations; legacy Operations paths redirect to AI Center.
- Duplicate Business invoice navigation was removed; its legacy nested route redirects to Finance Center.
- Duplicate Finance Reports navigation was removed; its legacy route redirects to Control Center analytics.
- Desktop sidebar now separates AI Center, Finance Center, Control Center and account utilities into distinct groups instead of grouping AI/Finance under Control.
- Page-level theme cleanup replaced pure-black hero gradients in Sales Activity, the AI office, Chat, Attendance Shifts, Infrastructure and Social Content/Campaigns/Analytics with charcoal-blue, and replaced hard-coded gray helper text with theme-aware muted text in Projects, Invoices and the AI office.
- Generated invoice footer branding now uses CODEX rather than CODEX SYSTEM.
- The editable SVG app-icon source has been aligned with the same blue CODEX C monogram used by the web favicon and Android launcher vector resources. The Android manifest continues to point to the existing mipmap launcher resource.
- Settings now exposes the System appearance option and preserves `system` when preferences are loaded from Supabase; previously the UI collapsed it to Light even though the app shell supported ThemeMode.system.
- Settings shortcuts now navigate directly to their canonical nested Control Center routes instead of relying on legacy aliases.
- The mobile More sheet no longer repeats Finance, AI Assistant or API Integrations under Control Center; Notifications and Profile are grouped separately under Account.
- The shared light-theme muted text token was darkened from `#94A3B8` to `#64748B`. Calculated contrast is now 4.51:1 on `#F7F9FC` and 4.76:1 on white, instead of 2.43:1 and 2.56:1 respectively; this brings normal-size muted text using this token to the WCAG AA contrast threshold.
- Business/Operations live overview summaries use existing providers; Finance and AI reuse existing operational panels.
- Dedicated AI Agents & Runs workspace added around the existing protected console and run history.
- Owner-only system logs and Excel import permissions retained under Control Center Settings.
- Selective Phase 56 review performed for the 68-file compare delta; inspected D9 feature files are newer/more complete than Phase 56 copies, and the sampled migration files are identical.
- Source-level static inventory of the new routes and shell entry points completed.

Still required before Phase 1 can be declared complete:
- Inspect every feature page, repository/provider and read/write contract, not just the center entry points.
- Complete the page-by-page state/action/permission matrix (loading, empty, populated, error, unauthorized, create/edit/detail).
- Finish the remaining file-by-file Phase 56 review where a unique behavior or migration is not covered by the sampled comparison.
- Review hard-coded colors and icon consistency inside individual feature pages, beyond the shared shell/theme.
- Review transitions, animation preferences, keyboard/accessibility behavior and responsive layouts on actual devices.
- Final tests and Android APK build are intentionally deferred to Phase 5 per the agreed project sequence. This report does not claim runtime acceptance or 100% completion.

## 12. Explicit non-actions

No `main` update, PR merge, force push, Vercel build/deploy, Production database write, test environment creation, sample Production data insertion, backup deletion, retention/expiry rule, or paid AI billing activation.
