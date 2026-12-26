# CODEX Offline / Sync implementation plan

## Current implementation (25 December 2026)

The app now has a lightweight Supabase Auth reachability monitor:
- Calls the documented `GET /auth/v1/health` endpoint with the project's publishable API key.
- Treats the service as reachable only when the endpoint returns HTTP 200 and identifies itself as `GoTrue`.
- Uses a seven-second request deadline and polls every 20 seconds while the workspace is mounted.
- Shows a bilingual workspace warning and manual retry when the Auth service cannot be reached.
- The monitor is explicitly a GoTrue reachability signal. It does not prove Database, Storage, Realtime, Edge Functions, or an individual write path is healthy.

This is still a deliberately limited offline workflow, not full offline capability. Task-status changes are queued and the Tasks list has a bounded encrypted read snapshot. Clients, projects, CRM, finance and other business repositories still depend on Supabase. There is no OS-level background worker.

## Non-negotiable safety rules

1. Supabase RLS and server-side permission checks remain authoritative. Local state is never authorization.
2. Do not queue finance mutations (invoices, payments, refunds, collections, contracts, quotation totals) for background replay in the first release.
3. Never store access tokens, refresh tokens, service-role keys, or passwords in the business-data cache or outbox.
4. Local data must be isolated by Supabase user ID and app installation. On sign-out or account switch, immediately hide the prior user's queue and prevent it from being read or replayed by the next user. Do not silently delete an unsynced encrypted queue or revoke its key; deletion requires an explicit user decision after the pending-work consequence is shown.
5. Every queued mutation must have a client-generated UUID, operation type, entity ID, schema version, creation time, base server version, and idempotency key.
6. Never silently overwrite server changes. Version mismatch moves the operation to a conflict state requiring a visible resolution.
7. Only allowlist specific low-risk operations for offline queueing. Unknown operations fail closed.
8. If the local key is unavailable, corrupted, or invalidated, do not fall back to plaintext.

## Proposed delivery sequence

### A. Connection awareness — implemented
- GoTrue reachability probe, timeout, retry, and workspace warning.
- Follow-up: add per-service health only where the endpoint is safe and documented; do not treat one health endpoint as global service health.

### B. Encrypted local persistence — task outbox and limited task snapshot implemented
- Added `EncryptedTaskStatusOutbox` in `lib/features/tasks/data/offline_task_status_sync.dart`.
- Uses AES-256-GCM authenticated encryption; per-user key material is held in `flutter_secure_storage`, with separate user-scoped associated data for the outbox and read snapshot.
- The mutation outbox is bounded to 100 operations / 64 KiB and stores task ID, target status, operation ID, base version and timestamps only — no task titles, client details, attachments, credentials, or finance data.
- A separate encrypted read snapshot stores task display fields for up to 100 tasks and 64 KiB of plaintext. It shrinks the selected list until it fits, fails closed if the key/envelope is missing or corrupt, and never turns cached task data into an offline mutation.
- Includes serialized writes, duplicate operation ID checks, per-user queue separation, and `clearUser(uid)` for explicit secure deletion of both snapshot and queue.
- The queue provider watches the auth session, so sign-out/account-switch hides the previous account's queue and snapshot and prevents them from being read as the next user. Unsynced data/key are deliberately retained under the original UID rather than silently deleted.

### C. Read-only offline views — limited Tasks view implemented; other modules open
- On network failure only, the Tasks provider falls back to the signed-in user's encrypted task snapshot, provided the session and previously resolved task permissions remain available.
- The UI displays an offline/stale snapshot warning. Create/edit/delete and attachment/detail actions are disabled; task-status changes remain available through the encrypted outbox.
- Pending task-status operations overlay the cached task status so queued intent remains visible; conflict-state operations are not silently overlaid.
- A successful online task fetch refreshes the snapshot. When the Auth reachability probe returns online, the task provider refreshes; while the snapshot remains active, foreground checks periodically retry the database even if Auth health is already online.
- This is not a general offline database. Clients, projects, CRM, finance, attachments, and other modules remain online-only.

### D. Durable outbox for low-risk operations — task-status UI integration implemented; background retry open
- Initial allowlist is task status changes only; task notes are not included yet.
- Added `OfflineTaskStatusSyncService` to replay encrypted operations through the server idempotency RPC and remove applied operations or retain visible conflict-state records. Sync calls are serialized in-app so the workspace-open, foreground timer, and user-action paths cannot concurrently replay the same queue; each replay captures and rechecks the requesting UID.
- No task assignment changes, project membership changes, quote status changes, or finance operations are queueable.
- Task checkbox and status-menu changes enqueue encrypted operations before replay. General task editing cannot change an existing task's status, so it cannot bypass the guarded RPC.
- Pending operations are replayed when the task workspace opens and when a status change is submitted. A foreground retry checks every 30 seconds while the Tasks workspace is open and the Auth reachability probe reports online. The timer is cancelled on provider disposal and checks that the same UID remains active. When a cached snapshot is displayed, it also periodically rechecks the task database. There is no OS-level background worker.

### E. Server idempotency and conflict control — server and client conflict path integrated; acceptance open
- Added private ledger `private.codex_offline_task_operations` and RPC `public.apply_codex_offline_task_status(uuid,uuid,timestamptz,text)` in Production migration `20261225141538` (file: `20261225141538_20261225142500_offline_task_status_idempotency.sql`). A follow-up migration `20261225141736` (file: `20261225141736_20261225143000_move_offline_task_status_impl_private.sql`) moved the SECURITY DEFINER implementation into the private schema and left the exposed public RPC SECURITY INVOKER.
- RPC requires an active authenticated account and `tasks.manage`; it enforces the existing task ownership/team boundary, locks the task row, checks the caller's expected `updated_at`, and relies on existing database triggers for dependency/status transition rules.
- Repeated operation IDs with identical actor/task/version/status return the stored outcome. Reuse with a different payload is rejected. A stale base version returns `conflict` and the observed server version.
- The ledger is in the private schema with no direct authenticated table privileges. The public RPC is SECURITY INVOKER; its private implementation is SECURITY DEFINER with an empty search path. EXECUTE is granted to authenticated and revoked from PUBLIC/anon on both function surfaces.
- Catalog verification confirmed the private ledger exists, the public RPC is SECURITY INVOKER, the private implementation is SECURITY DEFINER, authenticated EXECUTE is true, anon EXECUTE is false, direct authenticated ledger access is false, and task RLS remains enabled. The Security Advisor returned to its pre-existing 34 authenticated-callable SECURITY DEFINER warnings; the new public RPC no longer adds a warning.
- The Flutter sync service now calls the RPC using the task's server `updated_at` value and stable operation ID. A further Production trigger requires every new task to start as `todo` with no actual start/completion timestamp, so direct inserts cannot bypass dependency-aware status transitions. It retains operations after transport failures, removes structured server rejections, surfaces stale-version conflicts, and exposes a user-confirmed reapply action against the latest server version.
- No end-to-end operation was executed because no production task records may be created for testing. Conflict resolution and actual offline replay still require controlled acceptance using real authorized workflows.

### F. Acceptance and rollout — partially open
- The encrypted snapshot and read-only UI are implemented but still need controlled acceptance for offline/online transitions, app restarts, account switching, expired sessions, permission revocation, corrupted cache, conflicts, and concurrent edits.
- Test Android, Windows, and Web separately.
- Verify no sensitive data appears in logs, crash reports, or plaintext local files.
- Roll out behind a feature flag; keep offline mutation queue disabled until all acceptance checks pass.

## Release status

Connection awareness, the server-side idempotency/conflict primitive, a limited encrypted task-status queue, and a bounded encrypted task read snapshot are implemented and wired to the Tasks UI. Offline mode is read-only except for queued task-status changes. The UI shows pending/conflict counts and offers a user-confirmed conflict reapply. A foreground retry runs every 30 seconds while the Tasks workspace is open and Auth reachability is online; cached task data is periodically rechecked against the database. Cross-module offline views, an OS-level background worker, explicit user-controlled queue deletion, and platform/real-workflow acceptance remain open. Sign-out/account-switch isolation is implemented by session-bound queue visibility and per-user encryption; unsynced records are retained to avoid data loss. Do not describe Phase 1 as fully offline-ready.
