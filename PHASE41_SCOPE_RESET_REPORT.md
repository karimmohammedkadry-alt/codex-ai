# Phase 41 — CODEX Scope Reset & Backend Foundation

## Executive decision
The product scope is now explicitly **single-company software-company operations + CRM**. It is not a retail/trading ERP. The employee client-access rule is enforced at the database design level: each employee can read only clients whose current `assigned_to_user_id` equals their Firebase UID. Admins and managers can see the company client base.

## Completed in this phase
- Removed commerce-only feature folders: sales pipeline (commercial amount/status), products, inventory, quotations, invoices, and finance.
- Removed their routes and navigation entries.
- Rebuilt app-wide navigation around Home, Clients, CRM, Tasks, and More.
- Removed the duplicate bottom navigation bar from Tasks; AppShell is the sole global navigation owner.
- Replaced commerce-oriented reporting with operational KPIs: visible client count, tasks, completed/overdue/due-today tasks, CRM activities, and task completion ratio.
- Removed fake customer and CRM activity seed records from demo repositories.
- Added optional client assignment metadata to the domain model.
- Changed business role parsing to `codex_role` only. The JWT `role` claim is reserved for Supabase's Postgres API role (normally `authenticated`).
- Added UI guards for client creation and manager-only destructive actions. Database RLS remains authoritative.
- Added the initial single-company PostgreSQL schema and RLS policies for users, roles, permissions, client import batches/rows, clients, assignments, CRM activities, projects, project members, tasks, messages, notifications, KPIs, export logs, audit logs, preferences, and settings.
- Added atomic `assign_clients_bulk` RPC, export-log RPC, private Storage bucket, and a manual RLS test script.
- Added setup, import/export, security, and acceptance-test instructions.
- Updated old module tests to match the new product scope and removed tests for deleted commerce modules.

## Findings fixed in source
| Finding | Change |
|---|---|
| Navigation still exposed products, inventory, quotes, invoices and finance | Removed those routes and navigation links |
| Reports were coupled to commercial modules | Replaced with operational team/CRM metrics |
| Task screen had a second navigation bar | Removed; AppShell owns global navigation |
| Demo repositories included fictitious customer/CRM records | Cleared seeded identities; demo stores start empty |
| UI role parsing could confuse business `role` with Supabase JWT `role` | Only read Firebase custom claim `codex_role` |
| Employees could see client creation UI despite backend restriction | Hide create-client action for employee; router also guards route |
| Employee UI exposed delete controls for CRM activities/tasks | Hide manager-only delete actions in the UI |

## Known gaps — not yet completed
- No Supabase project is connected; no live migration has been applied.
- `supabase_flutter` integration and Firebase ID-token forwarding are not wired yet.
- Team and Projects UI screens are not yet implemented; their database schema is prepared.
- Excel upload/preview/validation/commit UI and trusted import Edge Function are not yet implemented.
- Actual file download/export implementation is not yet wired; database export logging foundation exists.
- Demo repositories remain in use for Clients, CRM and Tasks until backend adapters are implemented. They are empty, so this build must not be treated as persistent storage.
- `user_permission_overrides` is schema foundation; granular override evaluation is not yet wired end-to-end. Current effective baseline is Admin / Manager / Employee role behavior.
- Notifications are still task-derived/local in the Flutter UI; persistent notifications schema is prepared but not connected.
- Settings preferences remain in-memory in Flutter; per-user preference table is prepared but not connected.
- The SQL migration has not been executed against a live PostgreSQL instance. Its RLS tests have not run.

## Verification performed
- `pubspec.yaml` parses successfully.
- Source scan confirms removed commerce modules are no longer imported or routed.
- Relative Dart imports and dependency declarations were scanned.
- SQL migration and test scripts were inspected statically.
- ZIP archive integrity will be checked after packaging.

## Verification not performed
- `dart format`, `flutter analyze`, `flutter test`, Android build, and device testing were not run because Flutter/Dart SDK is unavailable in this execution environment.
- SQL migration execution, Supabase Auth handshake, Storage policies, and RLS integration tests were not run because no Supabase/Firebase project credentials/configuration were provided.

## Readiness conclusion
**Ready to begin cloud backend provisioning and controlled integration; not yet ready for production or real customer data.** The scope and initial schema are defined. Next requires the owner's Supabase/Firebase project setup and then the integration phase, live RLS tests, Excel import/export workflow, and Flutter repository adapters.
