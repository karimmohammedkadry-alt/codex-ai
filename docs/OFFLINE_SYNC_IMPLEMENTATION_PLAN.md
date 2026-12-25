# CODEX Offline / Sync implementation plan

## Current implementation (25 December 2026)

The app now has a lightweight Supabase Auth reachability monitor:
- Calls the documented `GET /auth/v1/health` endpoint with the project's publishable API key.
- Treats the service as reachable only when the endpoint returns HTTP 200 and identifies itself as `GoTrue`.
- Uses a seven-second request deadline and polls every 20 seconds while the workspace is mounted.
- Shows a bilingual workspace warning and manual retry when the Auth service cannot be reached.
- The monitor is explicitly a GoTrue reachability signal. It does not prove Database, Storage, Realtime, Edge Functions, or an individual write path is healthy.

This does **not** make CODEX an offline-capable app. Repositories still read/write Supabase directly. No offline business-data cache, mutation queue, or sync worker is enabled.

## Non-negotiable safety rules

1. Supabase RLS and server-side permission checks remain authoritative. Local state is never authorization.
2. Do not queue finance mutations (invoices, payments, refunds, collections, contracts, quotation totals) for background replay in the first release.
3. Never store access tokens, refresh tokens, service-role keys, or passwords in the business-data cache or outbox.
4. Cache must be isolated by Supabase user ID and app installation. On sign-out or account switch, revoke the local encryption key and clear that user's local cache/outbox.
5. Every queued mutation must have a client-generated UUID, operation type, entity ID, schema version, creation time, base server version, and idempotency key.
6. Never silently overwrite server changes. Version mismatch moves the operation to a conflict state requiring a visible resolution.
7. Only allowlist specific low-risk operations for offline queueing. Unknown operations fail closed.
8. If the local key is unavailable, corrupted, or invalidated, do not fall back to plaintext.

## Proposed delivery sequence

### A. Connection awareness — implemented
- GoTrue reachability probe, timeout, retry, and workspace warning.
- Follow-up: add per-service health only where the endpoint is safe and documented; do not treat one health endpoint as global service health.

### B. Encrypted local persistence — task outbox primitive implemented; offline cache open
- Added `EncryptedTaskStatusOutbox` in `lib/features/tasks/data/offline_task_status_sync.dart`.
- Uses AES-256-GCM authenticated encryption; per-user key material is held in `flutter_secure_storage`, with user-scoped associated data.
- Bounded to 100 task-status operations and 64 KiB; stores task ID, target status, operation ID, base version and timestamps only — no task titles, client details, attachments, credentials, or finance data.
- Includes serialized writes, duplicate operation ID checks, fail-closed handling when the encryption key is missing, per-user queue separation, and `clearUser(uid)` for secure deletion.
- This is an outbox primitive, not a general local database/cache. It is not yet wired into sign-out/account-switch lifecycle or task UI.

### C. Read-only offline views — not started
- Cache only records the signed-in user was already authorized to read.
- Display last successful sync time and a clear stale-data indicator.
- Disable destructive actions and any workflow whose permission cannot be revalidated.
- Revalidate session, account status, and permissions before every online operation.

### D. Durable outbox for low-risk operations — status-only outbox and sync service implemented; UI integration open
- Initial allowlist is task status changes only; task notes are not included yet.
- Added `OfflineTaskStatusSyncService` to replay encrypted operations through the server idempotency RPC and remove applied operations or retain visible conflict-state records.
- No task assignment changes, project membership changes, quote status changes, or finance operations are queueable.
- The outbox and sync service are not yet connected to task status controls, background retry scheduling, or conflict-resolution UI. No automatic replay is active.

### E. Server idempotency and conflict control — server primitive added; client integration open
- Added private ledger `private.codex_offline_task_operations` and RPC `public.apply_codex_offline_task_status(uuid,uuid,timestamptz,text)` in Production migration `20261225141538` (file: `20261225142500_offline_task_status_idempotency.sql`). A follow-up migration `20261225141736` (file: `20261225143000_move_offline_task_status_impl_private.sql`) moved the SECURITY DEFINER implementation into the private schema and left the exposed public RPC SECURITY INVOKER.
- RPC requires an active authenticated account and `tasks.manage`; it enforces the existing task ownership/team boundary, locks the task row, checks the caller's expected `updated_at`, and relies on existing database triggers for dependency/status transition rules.
- Repeated operation IDs with identical actor/task/version/status return the stored outcome. Reuse with a different payload is rejected. A stale base version returns `conflict` and the observed server version.
- The ledger is in the private schema with no direct authenticated table privileges. The public RPC is SECURITY INVOKER; its private implementation is SECURITY DEFINER with an empty search path. EXECUTE is granted to authenticated and revoked from PUBLIC/anon on both function surfaces.
- Catalog verification confirmed the private ledger exists, the public RPC is SECURITY INVOKER, the private implementation is SECURITY DEFINER, authenticated EXECUTE is true, anon EXECUTE is false, direct authenticated ledger access is false, and task RLS remains enabled. The Security Advisor returned to its pre-existing 34 authenticated-callable SECURITY DEFINER warnings; the new public RPC no longer adds a warning.
- The Flutter client outbox is not yet connected to this RPC. No end-to-end operation was executed because no production task records may be created for testing.

### F. Acceptance and rollout — not started
- Test offline/online transitions, app restarts, duplicate retries, account switching, logout, expired sessions, permission revocation, corrupted cache, conflicts, and concurrent edits.
- Test Android, Windows, and Web separately.
- Verify no sensitive data appears in logs, crash reports, or plaintext local files.
- Roll out behind a feature flag; keep offline mutation queue disabled until all acceptance checks pass.

## Release status

Connection awareness, the server-side idempotency/conflict primitive, and an encrypted task-status outbox/sync service are implemented as isolated building blocks. Read-only offline views, task UI integration, sign-out cleanup, background retry scheduling, conflict UI, and platform acceptance remain open. Do not describe Phase 1 as offline-ready until these are implemented and verified.
