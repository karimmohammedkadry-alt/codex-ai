# Phase 41.1 — Backend Foundation Hardening

## Objective
Close security gaps in the Phase 41 database foundation before connecting Flutter to a live Supabase project.

## Changes delivered
- Added `supabase/migrations/202611200002_security_hardening.sql` as a follow-up migration; the original migration is preserved for traceability.
- Inactive or unprovisioned Firebase identities now resolve to a null application UID and a `disabled` business role, preventing employee-scoped access through the previous fallback-to-employee behavior.
- Restricted `app_settings` reads to management roles.
- Removed direct Flutter update permission for `clients.assigned_to_user_id`; assignment ownership changes remain available through the atomic `assign_clients_bulk` RPC only.
- Removed the client-controlled custom-GUC bypass from the client assignment trigger.
- Made assignment history read-only to Flutter; changes are performed through the atomic assignment RPC.
- Revoked client-side writes to import staging batches/rows until a trusted importer is implemented.
- Revoked direct client writes to export logs and disabled the old RPC that accepted caller-supplied export row counts. Actual export + trusted logging must be implemented together in a server-side endpoint.
- Restricted team-wide announcements to admin/manager; employees may send direct messages.
- Added task-update guards preventing employees from reassigning tasks, changing creator identity, or attaching tasks to clients outside their assignment scope.
- Added `phase411_security_regression.sql` covering assigned-client visibility, assignment tampering, forged export logs, import staging writes, disabled users, settings visibility, and admin visibility.

## Important implementation note
The migration intentionally closes client-side write paths for Excel import/export. This means those workflows remain unavailable until their trusted server-side implementation is delivered in the Excel integration phase. Do not work around these restrictions by restoring direct table grants.

## Still not implemented
- Supabase project connection and migration execution.
- Firebase third-party JWT configuration and real sign-in handshake.
- Trusted Edge Functions for Excel import and export.
- Flutter Supabase repositories and live screens for team/projects.
- Effective per-user permission overrides end-to-end.
- Full database integration tests against a disposable Supabase project.
- Flutter formatting, analyzer, widget tests and Android build.
- Backup/restore drill and production monitoring.

## Verification performed
- Reviewed the source migration and generated hardening migration statically.
- Checked archive/source structure and ensured the original Phase 41 migration remains unchanged.
- SQL scripts were not executed: no `psql` client or live Supabase project was available.
- Flutter/Dart commands were not run: SDKs are not available in this environment.

## Readiness
The database foundation is safer than the prior Phase 41 package, but this is **not production-ready**. It is ready for controlled provisioning only after the owner creates Supabase/Firebase projects and the two migrations are executed and tested in a disposable environment.
