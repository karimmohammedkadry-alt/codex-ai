# Phase 47 — Implementation Status

## Implemented in this branch

- Added an explicit compile-time data mode using CODEX_DATA_MODE.
- Demo mode is opt-in, limited to non-production debug builds, and disabled in release builds.
- Added in-memory repositories for clients, CRM activities, tasks, projects, and notifications.
- Routed those four Riverpod repository providers through the local repositories when demo mode is enabled.
- Added a persistent in-app notice explaining that demo changes are temporary and are not written to the database.
- Added unit tests covering local repository reads and representative mutations across clients, CRM, tasks, projects, and notifications.
- Enabled GitHub Actions validation on this phase branch.

## How to enable local demo data

Run a debug build with:

```sh
flutter run --dart-define=CODEX_DATA_MODE=demo
```

The default mode remains Supabase. A release build cannot activate this demo mode.

## Known limitations — not yet complete

- Authentication and route protection still depend on Supabase. This change does not create an offline/demo login.
- CRM activity, dashboard KPIs, reports, user administration, profile, and access-policy services have not yet been migrated to local repositories.
- Demo changes are in-memory only and disappear when the process ends.
- GitHub Actions run 10 passed for the implementation commit: dependency installation, Flutter analysis, and the full Flutter test suite succeeded. See https://github.com/karimmohammedkadry-alt/codex-ai/actions/runs/46050446148.
- No schema, SQL, RLS, Storage, Auth, production records, or Supabase settings were changed.
- No production deployment or merge into main was performed.

## Next engineering tasks

1. Decouple authentication/session and access-policy contracts for a safe development demo session.
2. Move CRM activity and dashboard/report data behind repository interfaces.
3. Add local implementations for finance/HR/chat/AI-agent screen prototypes as those frontend modules are built.
4. Add integration tests for provider selection and prove demo mode initializes without Supabase.
