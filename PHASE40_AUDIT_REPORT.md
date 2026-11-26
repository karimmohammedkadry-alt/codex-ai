# Phase 40 — Architecture Audit, Optimization & Backend Strategy

## Input inspected
- `CODEX_SYSTEM_PHASE39_UI_POLISH.zip` (uploaded project archive).
- Source tree, dependencies, providers, repository implementations, router, auth bootstrap, role policy, report aggregation, and existing tests.

## Findings
Historical phase reports may describe earlier Firestore adapters or provider behavior. The active Phase 39 source tree was inspected directly; its current feature providers select Demo repositories.
1. Feature data providers still select in-memory Demo repositories. No business-data backend is active.
2. Dormant Firestore repository adapters existed only for clients, sales, and tasks; other domains had no matching Firestore adapter.
3. `firestore.rules` covered only a subset of the data model and was not a complete production policy.
4. The app used Firebase Auth already, while Firestore data adapters were unused.
5. Route policy previously allowed unspecified routes by falling back to `viewHome`; access-control lookup failures only blocked sales/reports.
6. Firebase-unconfigured startup allowed deep links to non-login routes and the login action could attempt to read an uninitialized auth provider.
7. Report loading fetched independent repositories sequentially; outstanding invoice totals repeatedly scanned the payment list per invoice.
8. Unused packages included Cupertino icons, Cloud Firestore, Drift, SQLite native libs, path/path_provider, Freezed and JSON annotation/codegen packages.
9. The archive contains only the Flutter app source, tests and docs; it does not include Android platform scaffolding or a generated lockfile.
10. Finance payment creation and invoice status updates are separate client-side writes; a failure between them can leave inconsistent state once persistent storage is enabled.
11. Inventory quantity checks currently exist in the demo repository only; they must be enforced transactionally in the database to prevent concurrent overselling.
12. Quote/invoice line validation and financial constraints need database-level enforcement (positive quantities, non-negative unit prices, valid discount/tax ranges, and immutable historical line snapshots).
13. The current user-scoped data concept does not yet model a shared company workspace. An explicit organization/member model is required for CODEX's multi-user business use.
14. Several documented capabilities remain partial: preferences are in-memory, CSV is clipboard-based, notifications are local/in-app, and profile image upload is not implemented.

## Changes made
- Removed dormant Firestore repository implementations and the incomplete Firestore rules file after selecting Supabase as the business-data direction. Demo repository interfaces and behavior were preserved.
- Removed dependencies confirmed unused by source import scan. Firebase Core/Auth remain because current authentication/profile/session code uses them.
- Added explicit route permissions for products, inventory, quotations, invoices, finance, CRM, notifications, and existing modules. Unknown routes now deny by default.
- Changed router behavior to allow only `/login` when Firebase is not configured. If authorization claims cannot be read, protected routes return to `/home`.
- Disabled the sign-in action until Firebase is configured and displayed an explicit setup notice.
- Changed report data loading to concurrent repository requests.
- Replaced repeated invoice-payment scans with a single payment-total index.
- Added tests for hybrid JWT claim naming, explicit route permissions, unknown-route denial, and unconfigured login state.
- Corrected the Clients screen label so Firebase Auth initialization is not misreported as Firestore data persistence.

## Roadmap adjustment
- Phase 40 is now the architecture audit and backend decision gate.
- Phase 41 becomes Firebase Auth + Supabase PostgreSQL integration and data migration.
- Phase 42 becomes security verification, backup/restore drills, production hardening, and release.

## Backend decision
Recommended direction: Firebase Authentication + Supabase PostgreSQL (with Supabase RLS). Do not use Firestore as a second source of truth for the same business entities. Details are in `PHASE40_BACKEND_DECISION.md`.

## Security notes
- UI route checks are a usability layer only. Supabase RLS policies must enforce tenant and role isolation in the database.
- For the Firebase Auth → Supabase integration, reserve JWT `role` for the Supabase database role (`authenticated`) and move CODEX business role to `codex_role`. Existing Firebase custom claims must be migrated by a trusted Admin SDK process before enabling the hybrid integration. Firebase UID values are strings and may not be UUIDs; RLS must use `auth.jwt()->>'sub'` with text IDs rather than assuming `auth.uid()` is safe.
- Never ship Supabase `service_role` keys or Firebase Admin credentials in the Flutter app.
- Multi-tenant company/workspace ownership must be represented explicitly (e.g. `organization_id`) before production data migration.

## Verification status
- ZIP integrity and source-level structural checks: performed.
- Dependency import scan: performed; removed packages had no source imports.
- Dart/Flutter formatting, analyzer, unit tests, integration tests, and APK build: not run because Flutter and Dart SDKs are not installed in this execution environment.
- No claim of build or test success is made.

## Known gaps not claimed as completed
- Atomic payment/invoice updates, inventory concurrency control, and financial validation constraints must be implemented in database transactions/constraints during Phase 41.
- Supabase project creation, schema migrations, RLS policies, Firebase third-party auth integration, and live data migration are not part of this phase.
- Android/iOS platform folders and Firebase native configuration are absent from the supplied ZIP and must be restored/generated from the actual app project before a device build.
- Offline sync, durable preferences, storage uploads, notification delivery, audit logging, backup automation, and production security review remain future work.
