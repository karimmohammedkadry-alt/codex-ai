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
