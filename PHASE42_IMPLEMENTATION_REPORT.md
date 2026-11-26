# Phase 42 — Supabase Integration & User Management (frontend implementation)

## Implemented
- Added `supabase_flutter` dependency.
- Added compile-time Supabase URL and anon/publishable key configuration.
- Supabase initializes only after Firebase and only when both public settings are present.
- Supabase requests use the signed-in Firebase ID token as the access token.
- Added a user management repository for `app_users` and owner-only RPC calls for role, active state, and permission override changes.
- Added an Arabic user management screen with refresh, user list, role selector, active toggle, and per-permission override controls.
- Added `/users` route. Existing access policy limits it to users with `users.manage` (Owner under the current policy); PostgreSQL RLS/RPC remains authoritative.
- No service-role key or Firebase Admin private key is included.

## Required environment values
Pass `SUPABASE_URL` and `SUPABASE_ANON_KEY` using Flutter `--dart-define` alongside the existing Firebase values. The anon/publishable key is public client configuration, not a service-role key.

## Important operational requirements
- Configure Firebase as a Supabase third-party JWT provider and apply migrations in documented order, including the 41.2 RBAC migration.
- The Owner must be provisioned through the trusted bootstrap process.
- The role/activation/override RPCs update database state and audit logs. Firebase custom claims synchronization is still a trusted server-side operation; use the provided Admin SDK script or a secure server endpoint to refresh claims. Never put Admin credentials in Flutter.
- No live Supabase credentials are included, so cloud calls and RLS behavior have not been integration-tested here.

## Verification status
- Source-level edits completed.
- Flutter analyze, Flutter tests, dependency resolution, and live Supabase integration tests were not run in this environment.
