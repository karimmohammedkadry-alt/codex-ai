## Phase 40 — Architecture Audit & Backend Strategy
- Removed unused packages and dormant Firestore adapters.
- Tightened route authorization defaults and Firebase-unconfigured behavior.
- Parallelized report loading and optimized outstanding-payment aggregation.
- Selected Firebase Auth + Supabase PostgreSQL/RLS as the recommended backend architecture.

## Phase 39 — UI Polish & Application Completion\n- Standardized shared theme components and spacing.\n- Enabled dashboard quick-action navigation.\n- Made the More menu scrollable on compact screens.\n\n# Phase 38 — Advanced Dashboard & Reports
- Added cross-module KPI dashboard, period filters, expense category breakdown, and expanded CSV clipboard export.

# Changelog

## Phase 19 — Session & Access Control Foundation
- Added Riverpod-managed GoRouter.
- Added auth-stream route refresh.
- Added redirect protection for `/home` and redirect for signed-in users from `/login`.
- Added Home sign-out action.
- Preserved Phase 18 minimal username/password login UI.
- Username is still treated as Firebase email pending backend username mapping.

## Phase 20 — Home Dashboard
- Reworked Home into a dashboard with greeting, responsive KPI cards, quick actions, tasks, sales, smart insights, and activity sections.
- Metrics remain placeholders until authorized real repositories are connected; no sample business values are fabricated.
- Added dashboard widget coverage and updated app smoke test for the auth-first route.
- Flutter analyzer, widget tests, and APK build remain unrun (SDK unavailable in the execution environment).


## Phase 21 — CRM Foundation: Clients Module
- Added client model and localized status labels.
- Added repository contract and demo-only local repository.
- Added Clients screen with name/company/phone/email search and status filter.
- Added client details screen and client card navigation.
- Connected Dashboard CRM bottom navigation to `/clients`.
- Sample records are explicitly demo data; no Firestore write/read integration yet.
- Flutter analyze/tests/build not run (Flutter SDK unavailable in execution environment).

## Phase 22 — Clients CRUD & Data Persistence
- Added client create/edit form with required-field validation.
- Added client deletion with confirmation and repository actions that refresh Riverpod data.
- Added Firestore repository scoped to `users/{uid}/clients` when Firebase is initialized.
- Kept an explicitly temporary in-memory demo repository when Firebase is not configured; demo changes do not survive app restart.
- Added create/edit routes and connected list/detail actions.

## Phase 23 — Sales Module
- Added Sale domain model and statuses.
- Added Firestore repository scoped to `users/{uid}/sales` plus in-memory demo fallback.
- Added sales list, completed-sales total, create flow, optional client association, status changes, and delete confirmation.
- Registered `/sales` route and connected the home bottom navigation destination.

## Phase 24
- Added sales pipeline analytics, revenue/value summaries, status filtering, date-range filtering, and navigation from Sales.

## Phase 25 — Tasks & Activities
- Added task model, repository implementations, Riverpod providers, task management screen, route, dashboard entry point, and domain test.

## Phase 26 — Notifications & Reminders
- Added in-app notifications center with overdue and due-soon task reminders.
- Connected dashboard notification action and registered notifications route.
- Added read/dismiss controls and loading/error/empty states.

## Phase 28 — Settings & User Preferences
- Added settings screen, Arabic/English locale selection, light/dark theme selection, in-app notification preference, account/session summary, and app version details.
- Added settings navigation from the Home dashboard.
- Preferences are currently in-memory and are not persisted across restarts.

## Phase 30
- Added Firebase custom-claim role model and role-aware route guards.
- Added Firestore rules template and access policy tests.

## Phase 31 — Application Architecture & Navigation
- Introduced a shared authenticated application shell with responsive bottom navigation / navigation rail.
- Centralized navigation destinations and moved secondary destinations into a More sheet.
- Removed duplicated Home navigation and retained login outside the authenticated shell.

## Phase 32 — Products & Services
- Added a frontend-only product and service catalog with demo data.
- Added search, type/category filtering, create/edit validation, and confirmed deletion.
- Added Products route and AppShell More-menu entry.
- Added repository CRUD tests (authored; not executed in this environment).

## Phase 41 — 2026-11-20
- Reset product scope to a single-company software operations platform + CRM.
- Removed products, inventory, quotations, invoices, finance and commercial sales modules from app source/routes/navigation.
- Replaced commercial reports with operational team/CRM metrics.
- Removed fictitious customer and CRM seed records and duplicate task navigation.
- Added initial Supabase PostgreSQL schema, RLS baseline, client assignment history/RPC, private storage, export audit foundation and setup/test documentation.
- Confirmed employee client visibility rule: assigned records only.

## Phase 41.1 — Backend Foundation Hardening
- Added a follow-up Supabase migration to deny access to inactive/unprovisioned users, restrict application settings, and protect client assignment ownership.
- Revoked direct client writes to assignment history, Excel import staging and export audit logs pending trusted server endpoints.
- Restricted team-wide announcements to management and added task ownership/client-scope guards.
- Added SQL security regression checks for assigned-client visibility, disabled users, settings, assignment tampering and forged import/export writes.
