# Phase 47 — Frontend and Architecture Baseline

## Branch baseline

- Base branch: phase45/backend-persistence
- Base commit: d34370a90924a126e8a298bc66fe474bf4f366e6
- This phase is intentionally separate from the schema-first phase46/finance-foundation branch.

## Verified repository structure

The Flutter app currently contains:
- Shared app shell and GoRouter navigation.
- Home, login, clients, CRM, tasks, projects, notifications, reports, settings, profile, and user-management screens.
- Repository interfaces for clients, tasks, projects, notifications, and session.
- Supabase implementations currently wired into core providers.
- Existing widget/module tests and a GitHub Actions CI workflow.

## Current architectural findings

1. Repository interfaces exist for several feature areas, but core providers instantiate Supabase repositories directly. This means the current app is not yet database-independent.
2. Authentication, session routing, and access-policy loading currently depend on Supabase. A true database-last implementation must explicitly separate the development/demo session from production authentication rather than silently treating a missing Supabase client as a working login.
3. Clients, tasks, projects, and notifications have repository interfaces with Supabase-backed implementations. Equivalent local/demo implementations and a single provider selection boundary are not yet established.
4. The current navigation exposes Home, Clients, CRM, Tasks, Projects, Notifications, Reports, Profile, Users, and Settings.
5. The current navigation does not yet expose complete Finance, HR, CODEX Chat, or AI Agents modules.
6. No 3D Office route or navigation destination was found in the inspected app shell/router. Keep it excluded from all new scope and documentation.

## Phase 47 acceptance criteria

- Establish an explicit app data mode (demo/local versus production) with no silent fallback that could misrepresent persistence.
- Introduce local/demo repository implementations behind existing interfaces for the first feature slices.
- Keep all demo/sample records visibly identified as demo data.
- Keep Supabase initialization and production auth isolated; do not change the live Supabase project in this phase.
- Add tests proving demo mode can construct repositories without a Supabase client.
- Preserve current navigation and visual identity while planning missing module screens.
- Run formatter, analyzer, and tests in CI; record actual outcomes.

## Out of scope for this phase

- Database schema, SQL migrations, RLS, policies, Storage, production records, or Supabase Auth changes.
- Production deployment or merging into main.
- Implementing the virtual 3D office.
