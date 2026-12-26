# Company and Team — Stage 5

This document records the source-level review and live-schema checks for user management, profiles, departments, roles, and permissions.

## User management
- The Owner-only user directory supports search and filters by role, department, and active state.
- Account creation is handled by the trusted `codex-create-user` Edge Function. The UI cannot create Owner accounts; Owner provisioning remains a separate protected operation.
- Role and department changes use audited database RPCs rather than direct `app_users` writes.
- Account activation/deactivation revokes active Auth sessions. User deletion is a soft delete that preserves historical references and revokes sessions.
- The Owner cannot deactivate or delete their own account, and the database protects the last active Owner.
- Per-user permission overrides and reusable department-aware permission templates are managed through dedicated RPCs.

## Roles, departments, and permissions
- Application roles are `owner`, `admin` (Manager in the UI), and `member` (Employee in the UI).
- Employee departments are `sales`, `marketing`, and `social` (Media in the UI).
- Effective permissions are resolved by the database from role defaults, department permissions, permission templates, and per-user overrides.
- The Flutter permission enum and live `public.permissions` catalog both contain 76 permission keys.
- User administration remains Owner-only; non-Owner permission overrides cannot grant `users.manage`.

## Profile
- The profile page displays the current user's name, username, role, department, and job title.
- Display-name changes use the `update_own_profile_name` RPC.
- Password changes use Supabase Auth and the shared password security service.
- Supabase Auth's minimum password length is 6 characters; the UI and trusted account-creation Edge Function both enforce that floor.

## Database reconciliation
- The live `CODEX SYSTEM` Supabase project is active and healthy.
- Live schema checks confirmed `app_users.deleted_at`, `app_users.deleted_by_uid`, `get_codex_effective_permissions()`, `delete_codex_user(text)`, and `set_codex_user_active(text, boolean)`.
- The live migration history records the user-lifecycle migration as version `20261226112508`, name `codex_user_lifecycle_effective_permissions`.
- The repository migration filename was aligned to that exact applied version to prevent a duplicate pending migration. No SQL was re-applied and no user data was changed.

## Validation limits
- Source review and read-only live database checks were performed.
- Flutter format/analyze, automated tests, app builds, and visual QA remain deferred to Stage 8.
- No test environment was created.
- No manual Vercel deployment was initiated. The branch's automatic Vercel integration checks reported `Deployment rate limited — retry in 24 hours` for `codex-ai` and `codex-system`; no successful deployment was recorded.
- No merge to the default branch was performed.
