# Phase 53 — Owner & Permissions UX

## Scope
Advance the fourth frontend roadmap item: make the Owner's user and permission-management workflow clearer, safer, and easier to use on phone, tablet, and desktop.

## Existing contracts inspected
- The user-management screen is `lib/features/users/presentation/users_page.dart`.
- The canonical role vocabulary is Owner, Admin, and Member.
- The permission catalogue is `CodexPermission` in `lib/core/security/access_policy.dart`.
- Existing repository actions call the established Supabase RPCs for role changes, active status, and permission overrides.
- The existing RBAC migration defines Owner-only permission/role management and prevents editing Owner permission overrides.
- Client-side access policy is navigation UX only; PostgreSQL RLS/RPC authorization remains authoritative.

## Implemented in this phase
- Replaced the one-permission-at-a-time close/reopen flow with a dedicated grouped permissions editor.
- Grouped permissions into Workspace & Clients, CRM, Operations, and Administration.
- Made each permission's three states explicit: Role default, Allow, and Deny.
- Added a clear explanation that overrides apply to one user and the role default remains the fallback.
- Added a change-aware Save button and a saving state.
- Added loading, retry, and failure feedback.
- On save, only changed overrides are sent; unchanged permissions are not rewritten.
- The editor is not offered for Owner accounts, matching the database rule that Owner access is unconditional.
- Preserved the existing three-role dropdown and the existing confirmation step for role changes.
- Added the Phase 53 branch to the Flutter validation workflow.

## Security boundaries
- No role is promoted in the client without the existing `set_codex_user_role` RPC.
- Permission changes use the existing `set_codex_user_permission` / `clear_codex_user_permission` RPCs.
- No direct client write to permission tables was added.
- No Owner account can be edited through the granular permission editor.
- The interface does not claim to enforce data-level security. RLS and trusted RPC checks remain the security boundary.
- No Supabase production schema, Auth, RLS, Storage, or secret was changed.
- No merge to `main` and no production deployment.

## Known limitation to verify
- Multiple changed overrides are submitted sequentially through existing RPCs. If a later request fails, earlier requests may already have succeeded; the UI explicitly warns about this. Atomic batch-save behavior would require a separately reviewed backend RPC and is not included here.

## Validation gate
- Run `flutter analyze --no-fatal-infos`.
- Run the complete `flutter test` suite.
- Review Arabic RTL and English LTR, narrow phone width, and wide desktop width.
- Verify loading/retry/error states and the save/no-change states.
- Verify role changes remain Owner-only through backend RPC enforcement; client visibility is not sufficient proof.
- Keep comprehensive end-to-end and production authorization testing for the final QA phase.
