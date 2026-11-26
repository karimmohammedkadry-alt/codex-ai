# CODEX System — Phase 41.1

## What this phase does
This is a security-hardening follow-up to the Phase 41 scope/database foundation. It does not connect the app to Supabase yet.

### Apply in order
1. `supabase/migrations/202611200001_initial_codex_schema.sql`
2. `supabase/migrations/202611200002_security_hardening.sql`

Run these only in a disposable Supabase project first, then execute:
- `supabase/tests/client_assignment_rls.sql`
- `supabase/tests/phase411_security_regression.sql`

## Security fixes
- Disabled/unprovisioned Firebase accounts no longer inherit employee access.
- Employees cannot directly update `assigned_to_user_id`.
- Assignment history is read-only to Flutter; assignment changes go through `assign_clients_bulk`.
- Import staging tables are server-managed until a trusted importer is deployed.
- Export logs cannot be forged by Flutter; the previous caller-supplied-count RPC is disabled.
- App settings are restricted to Admin/Manager.
- Only Admin/Manager can send team-wide messages.
- Employees cannot reassign tasks or attach tasks to clients outside their assignment.

## Current limitations
- No Supabase/Firebase project has been connected by this package.
- No SQL was executed against PostgreSQL during this phase.
- No Flutter analyzer, test, or Android build was run because Flutter/Dart SDKs were unavailable.
- Excel import/export, team/project screens, persistent repositories, and end-to-end permission overrides remain later implementation work.

## Owner action
Create the Supabase and Firebase projects and provide only the non-secret Project URL, Publishable Key, and Firebase Project ID when ready. Never share database passwords, service-role keys, or Firebase Admin private keys in chat or place them in Flutter.
