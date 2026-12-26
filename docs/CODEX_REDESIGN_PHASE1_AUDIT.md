# CODEX Full Redesign — Phase 1 Audit & Design Baseline

Date: 2026-12-19
Repository: `karimmohammedkadry-alt/codex-ai`
Development branch: `codex/phase1-core-redesign-ai-foundation`
Supabase Production project: `CODEX SYSTEM` (`oogqvkespiaevnmuvozb`)

## 1. Phase 1 purpose

This phase establishes a verified baseline before visual or schema changes:
- inventory existing routes, screens, navigation, themes, loading and authentication behavior;
- compare current source and live Supabase schema/migration state;
- identify existing functionality to preserve, gaps, and design conflicts;
- record the approved design contract for the following implementation phases.

This is an audit and specification artifact. It does not claim that the full redesign, missing pages, or new workflows have been implemented.

## 2. GitHub state

- The development branch exists on GitHub.
- Current branch head observed: `60b00fe9e46958809dcd01bce62fca4ce4c3f6a8`.
- Comparing `main` to the development branch reports the development branch is ahead by 459 commits and behind by 0. The branch already contains the previously completed development work; it is not an unpushed local-only set of commits.
- No merge to `main` is performed as part of this audit.
- No Vercel deployment/build is triggered.

## 3. Current application navigation and routes

The current router contains 33 GoRouter entries, including the login/root aliases, nested detail/edit routes, and the following product routes:

- `/home`
- `/clients`, `/clients/new`, `/clients/:clientId`, `/clients/:clientId/edit`
- `/crm`
- `/tasks`
- `/chat`
- `/social`, `/social/accounts/:accountId`
- `/attendance`, `/attendance/shifts`
- `/contracts`
- `/projects`, `/projects/:projectId/lifecycle`
- `/knowledge`
- `/sales`
- `/targets`
- `/audit`
- `/automation`
- `/ai`
- `/integrations`
- `/infrastructure`
- `/invoices`
- `/erp`
- `/notifications`
- `/reports`
- `/settings/excel-training`, `/settings`
- `/profile`
- `/users`

The current shell already has responsive desktop sidebar, tablet navigation rail, and mobile bottom navigation with a More action. Current navigation is still a list of feature destinations rather than the approved six-hub information architecture.

## 4. Existing loading and authentication findings

### Startup loading
- The current startup screen is white and blue, with a CODEX mark and linear progress indicators.
- It is not yet the requested skeleton-first startup experience.
- A reusable `CodexLoadingSkeleton` exists and is used while workspace permission policy is loading or unavailable. It is a useful foundation, but its page composition and shimmer behavior must be reviewed and unified with the new design system.

### Login
- Authentication already uses username and password through the existing username login flow.
- The current login page still exposes language and theme controls on the login screen. This conflicts with the newly approved minimal login.
- The approved login must contain only: CODEX mark, Username field, Password field (with show/hide affordance), and Sign In button. No forgot-password, Google, Apple, language switch, theme switch, sign-up, or additional login methods.
- Keep existing secure authentication and error handling; simplify the visible login options without weakening the authentication flow.

### Theme and language
- Light theme is already implemented and should become the only default at startup.
- Dark theme exists and should remain available only from Settings.
- The current Settings page exposes Light, Dark, and System. The approved design contract is Light by default and Dark as an explicit Settings choice; remove the System choice from the redesigned experience unless a later explicit decision changes this.
- Arabic/English support remains a product capability, but language selection must not appear on the login screen. Language preference belongs in Settings/profile preferences.

## 5. Live Supabase baseline (read-only inspection)

Project status observed: `ACTIVE_HEALTHY`, region `eu-west-1`, PostgreSQL 17.

- Production migration ledger: 154 entries.
- Latest ledger migration: `20261219203225_phase1_policy_and_index_hardening`.
- The current branch documentation records 154 migration files aligned with 154 Production ledger entries. No pending migration gap was identified in this inspection.
- Public base tables observed live: 86.
- Tables with RLS enabled: 86/86.
- Sample live counts: 3 app users, 3 roles, 71 permissions, 185 role-permission links, 0 per-user permission overrides, 264 clients, 0 projects, 0 tasks, 2 social accounts, and 0 AI Agent profiles.
- These counts describe the current database snapshot only. They do not prove all UI workflows or provider integrations are working.
- Existing production Edge Functions: 11 active functions. The AI Agent runtime function is not among the deployed functions in the observed inventory.
- No schema or business data was changed in this audit. Since the migration ledger is aligned and no new schema change is required by Phase 1, there is no outstanding migration to merge/apply right now. Do not create an empty or duplicate Production migration just to perform a merge.

## 6. Existing security and operational findings to carry forward

The current Supabase issue scan reports:
- leaked-password protection is disabled;
- 19 authenticated-executable SECURITY DEFINER functions are flagged for review;
- performance findings include uncovered foreign keys and unused-index notices.

These are review items, not proof of an exploitable vulnerability. Review each function with its grants, authorization checks, RLS interaction, and intended use before changing it. Do not bulk-revoke functions or drop indexes solely to silence advisories.

## 7. Approved redesign contract

### Brand and visual language
- Default theme: White / Light.
- Primary accent: Electric Blue (design token target `#2563EB`; current code uses a related blue and must be normalized during implementation).
- Supporting colors: neutral ink, cool gray, subtle borders, semantic status colors.
- Logo: retain the current CODEX identity during the redesign, while allowing a future C-lettermark refinement. Do not silently replace the official logo asset before the mark is approved.
- Visual direction: modern, premium, clear, business-focused; avoid noisy gradients and excessive glass effects.
- Layout: desktop collapsible sidebar; tablet adaptive navigation; Android bottom navigation plus More; responsive content grids.

### Authentication and startup
- Startup: white background, centered CODEX mark, animated skeleton shimmer for the workspace shell/content; no dark splash.
- Login: username + password + Sign In only.
- No Forgot Password, Google, Apple, sign-up, language control, or theme control on login.
- Preserve password visibility affordance and clear, safe authentication feedback.

### Motion and interaction
- Use restrained, purposeful transitions for route changes, sidebars, menus, dialogs, cards, and status feedback.
- Skeleton shimmer while data is loading; avoid indefinite fake progress.
- Use subtle stagger/fade/slide for content entry and count animation only where it improves comprehension.
- Respect reduced-motion preferences and avoid animations that delay interaction.

### Information architecture
The target navigation remains six hubs:
1. Home
2. Business Hub
3. Operations Hub
4. Social Hub
5. Team Hub
6. Control Center

Keep shared search, notifications, calendar, activity feed, quick actions, help, and profile accessible without creating redundant top-level hubs.

### Permission model
- Role-based permission templates as the starting configuration.
- Individual employee permission overrides remain independently customizable.
- Home dashboard and visible pages are role/specialty-aware.
- Separate View, Create, Edit, Delete, Assign, Approve, Export, View All, Manage, and Publish permissions where relevant.
- Enforce permissions in UI, server/API, Edge Functions, and Supabase RLS. Navigation hiding alone is not authorization.
- Preserve the existing Owner/Admin/Employee system hierarchy and department compatibility unless the implementation audit proves a safe, approved migration is required.

### Explicit exclusions
- No Payroll.
- No standalone Customer Support hub.
- No standalone Document Center.
- No electronic signatures or signature workflow.
- No leave/holiday management system.
- Do not break existing social account connections, credentials, posts, or stored data.

## 8. Phase 1 implementation checklist

- [x] Confirm repository and development branch.
- [x] Confirm the branch is already published to GitHub.
- [x] Inventory current route definitions and responsive shell behavior.
- [x] Inspect current login, startup loading, skeleton, theme, and settings implementations.
- [x] Inspect live Supabase migration ledger and RLS coverage.
- [x] Record approved design decisions and explicit exclusions.
- [ ] Complete a page-by-page source inventory for every feature directory, including repository/provider dependencies and permission gates.
- [ ] Map each target hub page to existing route/screen, partial implementation, or missing implementation.
- [ ] Build a screen-state matrix: loading, empty, populated, error, unauthorized, create/edit/detail.
- [ ] Complete a data-contract matrix linking each target page to existing tables/RPCs/Edge Functions and identify genuine schema gaps.
- [ ] Review existing navigation and permission mappings for the target six-hub structure.
- [ ] Approve the detailed design tokens, component library, and transition rules before implementation work begins.

## 9. Phase 1 exit criteria

Phase 1 is not complete until all unchecked inventory and mapping tasks above are completed and reviewed. No UI page is considered complete solely because a route exists. No feature is considered operational solely because a table or RPC exists. Runtime acceptance, role-by-role checks, and controlled production release remain separate gates.


## 10. Verified feature-directory inventory

The recursive repository tree contains 60 files under `lib/features`, grouped as follows. This is a source inventory, not a claim that every feature is complete.

| Feature directory | Existing source files / screens |
|---|---|
| ai | AI assistant page, Agent console dialog, Agent memory dialog, 3D Office dialog, AI Operations dashboard panel |
| attendance | Attendance page, shifts page, Cairo business-date provider |
| audit | Audit logs page |
| auth | Login page |
| automation | Automation page |
| chat | Chat page |
| clients | Clients page, client details, client form, repository, providers, domain model, Excel codec |
| contracts | Client contracts page |
| crm | CRM page, repository, providers, activity model |
| erp | ERP page, finance panels |
| home | Home page, employee workspace page |
| infrastructure | Infrastructure page |
| integrations | Integrations page |
| invoices | Client invoices page |
| knowledge | Knowledge base page |
| landing | Landing page |
| notifications | Notifications page, repository, providers |
| profile | Profile page |
| projects | Projects page, project lifecycle page |
| reports | Reports page |
| sales | Sales pipeline page, sales activity page |
| settings | Settings page, settings providers, app lock guard/pad/settings card, Excel import training page |
| social | Social hub page, account dashboard, analytics page, campaigns page, content page |
| targets | Employee targets page |
| tasks | Tasks page, repository, providers, task model |
| users | Users page, user management repository |

## 11. Existing-route to target-hub mapping

| Existing route | Existing screen | Target destination | Phase 1 assessment |
|---|---|---|---|
| `/home` | RoleBasedHomePage | Home | Exists; role-specific workspace needs full review |
| `/clients` + detail/new/edit | Clients screens | Business Hub / Clients | Exists |
| `/crm` | CrmPage | Business Hub / CRM | Exists |
| `/sales` | SalesPipelinePage | Business Hub / Sales | Exists |
| `/contracts` | ClientContractsPage | Business Hub / Contracts | Exists |
| `/invoices` | ClientInvoicesPage | Business Hub / Invoices & Collections | Exists; collections-specific screens need verification |
| `/tasks` | TasksPage | Operations Hub / Tasks | Exists |
| `/projects` + lifecycle | Projects screens | Operations Hub / Projects | Exists |
| `/knowledge` | KnowledgeBasePage | Operations Hub / Knowledge Base | Exists |
| `/automation` | AutomationPage | Operations Hub / Automation | Exists |
| `/social` + account detail | Social screens | Social Hub | Exists; content, campaigns, analytics have feature files but not all separate routes |
| `/chat` | ChatPage | Team Hub / Chat | Exists |
| `/attendance` + shifts | Attendance screens | Team Hub / Attendance & Shifts | Exists |
| `/users` | UsersPage | Team Hub / Employees & Access | Exists; dedicated role/template/override/audit screens not established as separate routes |
| `/targets` | EmployeeTargetsPage | Team Hub / Targets & Performance | Exists |
| `/ai` | AiAssistantPage | Control Center / AI Center | Exists; separate Agent management, scoped memory, operations and 3D Office components exist, but not all as dedicated routes |
| `/erp` | ErpPage | Control Center / Finance | Exists |
| `/reports` | ReportsPage | Control Center / Reports & BI | Exists |
| `/integrations` | IntegrationsPage | Control Center / Integrations | Exists |
| `/infrastructure` | InfrastructurePage | Control Center / System Health | Exists |
| `/audit` | AuditLogsPage | Control Center / Audit & Security | Exists |
| `/settings` | SettingsPage | Control Center / Settings | Exists |
| `/notifications` | NotificationsPage | Shared / Notification Center | Exists |
| `/profile` | ProfilePage | Shared / My Profile | Exists |

## 12. Confirmed redesign gaps and decisions

### Authentication screen
Source review confirms the current login page includes:
- username and password fields;
- a language toggle;
- a theme toggle;
- password visibility control;
- authentication error handling and service readiness feedback.

Required change:
- Keep username, password, password visibility, Sign In, and necessary error feedback.
- Remove language and theme controls from login.
- Do not add forgot-password, Google, Apple, registration, or other sign-in options.
- Keep language preference available after login in Settings/profile preferences.

### Theme behavior
- Light is already the default in the theme provider.
- Dark theme is already implemented.
- Settings currently exposes Light and Dark choices in the visible selector, while the persisted preference parser also accepts `system`. The target UX should expose Light and Dark only.
- The root application theme wiring must be reviewed before changing provider persistence so a saved Dark preference remains usable and first-time users start in Light.

### Permission administration
- A user-management screen and repository exist.
- The repository reads `user_permission_overrides` and calls existing RPCs for role, active state, department, set permission, and clear permission.
- The live snapshot showed zero per-user overrides.
- Separate navigable screens for Role Management, Permission Templates, Employee Permissions, Access Control, and Permission Audit are not present in the observed route list.
- Before designing new tables, map the current `roles`, `permissions`, `role_permissions`, `user_permission_overrides`, helper functions, and RLS policies. Prefer extending existing structures over duplicating the RBAC model.

### Social Hub
- The source tree already contains separate content, campaigns, analytics, and account-dashboard page components.
- The current route list only exposes the Social Hub root and account detail route. Phase 1 must inspect how the existing hub composes these components and decide whether they become tabs/subroutes or remain a single integrated workspace.
- Existing account connections, OAuth tokens, posts, provider metrics, and sync state are preservation-critical.

### Shared / missing route candidates
The target sitemap includes screens or workflows that do not appear as dedicated routes in the observed router. These are candidates for new screens or nested tabs, not automatic instructions to create duplicate database entities:
- Leads / follow-ups and sales activity detail.
- Quotation list/detail/create/edit, if not already integrated inside Sales.
- Collections and payment receipt/reversal views, if not already integrated inside Invoices/ERP.
- Project milestones, project files, issue/bug tracking.
- Social content editor, calendar, scheduled/published/failed/revision views, team workflow, inbox.
- Employee detail/create/edit, departments, role management, permission templates, employee overrides, access control, permission audit.
- Unified calendar, global search results, activity feed, quick actions, help center.
- AI Agent registry/management and Agent run/approval/history views.
- Backup/recovery and release-management views.
- Dedicated system status / API integration log views, if not already available as panels within current pages.

## 13. Phase 1 page-by-page completion matrix

For every target screen, record:
1. route or navigation entry;
2. source widget/page and provider/repository;
3. Supabase tables, views, RPCs, and Edge Functions used;
4. permissions checked in UI and enforced server-side/RLS;
5. supported actions (view/create/edit/delete/assign/approve/export/manage/publish);
6. loading, empty, populated, error, and unauthorized states;
7. data-preservation and migration implications;
8. responsive layout requirements.

No schema changes should be proposed until the mapping above establishes a genuine data-model gap. Existing Production data must not be deleted, reseeded, or overwritten as part of a visual redesign.


## 14. Verified Production data-contract findings (read-only)

### Existing RBAC model

The live schema already contains:
- `roles(role_key, display_name, description)`
- `permissions(permission_key, description)`
- `role_permissions(role_key, permission_key, is_allowed)`
- `user_permission_overrides(id, firebase_uid, permission_key, is_allowed, granted_by, created_at)`
- `department_permissions(department_key, permission_key, is_allowed)`
- `app_users` with role, job_title, department, active state, username, and profile fields.

Live roles are currently:
- `owner` — Owner
- `admin` — Admin
- `member` — Member

Live permission assignment snapshot:
- Owner: 66 allowed permission rows out of 66.
- Admin: 54 allowed permission rows out of 64.
- Member: 24 allowed permission rows out of 55.

The current model already supports role-level permissions, department-level permissions, and per-user overrides. Do not replace it with a second competing RBAC schema. The design needs a clear distinction between:
- account authority role (Owner / Admin / Member);
- employee specialty/job function (Sales / Marketing / Media / Developer / Finance / Operations);
- department;
- permission template / baseline;
- individual per-user overrides.

The current database does not expose a standalone `departments` table in the inspected public schema; department identity is currently stored as text in `app_users.department` and as `department_key` in `department_permissions`. A proper Departments Management screen therefore needs a data-model decision, not just a UI form.

### Important legacy and excluded-feature findings

- `app_users.firebase_uid` and `user_permission_overrides.firebase_uid` remain in the live schema, and existing RLS policies use `private.current_firebase_uid()`. The current username sign-in is implemented through the Supabase Edge Function, but these legacy column/helper names must not be renamed or dropped casually. Trace their actual JWT/user identity semantics and all dependencies before any migration.
- The live permission catalog still contains `signatures.manage` and `signatures.view`. Electronic signatures are explicitly excluded from the redesigned product. Hide/remove the signature workflow from product navigation and new UI, but do not delete historic records or revoke database permissions until all references, contracts, policies, and audit dependencies have been traced and a safe deprecation migration is prepared.
- The permission catalog still contains `tickets.*` support permissions. This does not require a standalone Customer Support hub. Preserve any existing records and allow only relevant embedded workflows if they are still used; do not add a new top-level support section.
- The catalog contains `bugs.*` and `qa.*` permissions, indicating existing support for project issue/quality workflows that should be surfaced in Operations Hub rather than rebuilt from scratch.

### Social data contract

The live schema includes `social_accounts`, `social_campaigns`, and `social_posts`, with account connection status, provider account/post identifiers, sync timestamps/errors, post scheduling/publication timestamps, and campaign relationships. These existing structures are the starting point for Social Hub. Before any change, map the OAuth token vault and Edge Function paths as well as the RLS policies; never expose tokens in client code or replace account records during visual work.

### Other data-model cautions

- `clients` already supports owner/assignment, source/status, notes, custom fields, archive state, last contact, and next follow-up. Avoid duplicating a lead table unless the business lifecycle requires a genuinely separate entity.
- `tasks` already links optional projects and clients and stores assignee, due/start/completion times, estimates, and automation metadata.
- `projects` already stores owner, creator, status, priority, and date range.
- Finance/ERP, invoice/payment, contracts, and project lifecycle workflows have existing schema and atomic RPC work from prior development. Map those contracts before adding any replacement tables.

## 15. Updated Phase 1 risks and non-negotiable safeguards

1. No duplicate role/permission tables or parallel permission engine.
2. No destructive removal of Firebase-named columns/helpers until their Supabase JWT identity dependencies are fully traced.
3. No electronic signature UI in the redesigned product; historical database artifacts remain untouched until safe deprecation is proven.
4. No new standalone Customer Support hub and no Payroll or Document Center.
5. No department table migration until current department permission semantics and existing user values are inventoried.
6. No social OAuth/token changes during visual redesign.
7. No Production migrations are justified by this audit alone. Any future schema change must be created as a migration file through the established workflow, reviewed, and separately approved before Production application.


## 16. Additional screen behavior findings

### Startup gate and first loading screen
- `main.dart` uses a startup gate before constructing `CodexApp`.
- While startup is in progress, it displays a separate white splash with the CODEX mark, decorative glow, and linear progress indicators.
- This is not a content-shaped skeleton. The target is a branded white startup/loading experience that uses a compact logo mark plus realistic skeleton placeholders for the shell/content when the app is preparing data. Avoid showing fabricated percentage progress when no measurable progress exists.
- `CodexApp` already uses a 220ms Fade + very small Slide transition through `AnimatedSwitcher`, and shows `CodexLoadingSkeleton` while the router child is unavailable. Preserve and refine this rather than adding competing transition systems.

### Existing employee permission workflow
- `UsersPage` already has a per-employee permission dialog.
- The dialog reads the employee's existing overrides and writes through the current repository RPCs to set or clear an individual override.
- This is real existing functionality and must be retained. The redesign should turn it into a clear Employee Permissions page/detail experience and add the missing template/role/access views around the same permission engine.
- The current employee list labels some departments as Sales, Marketing, Media, and Management. This is presentation mapping over text values, not evidence of a normalized department catalog.
- Owner permission controls are locked in the current dialog. Preserve Owner protection and verify Admin delegation limits in the full permission audit.

### Social Hub composition
- The Social Hub is currently a tabbed workspace with Accounts, Content, Campaigns, and Analytics.
- Dedicated content, campaign, and analytics page widgets already exist and are embedded inside the tab view.
- Keep this as the baseline for the new Social Hub; add route/deep-link support only where it materially improves navigation, refresh behavior, and permission handling.
- The account area explicitly distinguishes a pasted profile link from a verified OAuth connection. Preserve this distinction in all status labels and dashboards.

### Login exact current behavior
- The username and password fields, password visibility control, and Sign In button are already present.
- The language and theme toggle controls are currently rendered in the login header.
- The redesign change is narrow: remove only those login-page toggles and their callbacks from the login presentation component; do not alter username authentication, Supabase Edge Function invocation, password visibility, error mapping, or loading/disabled state.

## 17. Design baseline derived from source

- Existing light theme already uses a blue primary palette, white surfaces, cool-gray background/borders, Material 3, and Arabic Noto Naskh typography.
- The existing primary blue is `#0756D9` in the shared theme; startup uses a brighter `#087BFF`. Normalize the design tokens during the implementation phase to the approved Electric Blue token `#2563EB`, after reviewing contrast and component states.
- Dark theme exists and uses a deep navy surface system; keep it available from Settings only.
- The application already supports Arabic and English locales. Keep the feature but do not show a language switch on Login.
- Existing route transition is short and restrained (220ms). New transitions should remain subtle, respect reduced motion, and not stack multiple animations on the same navigation event.
