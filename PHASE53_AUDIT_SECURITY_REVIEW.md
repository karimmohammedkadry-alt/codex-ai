# Phase 53 — Audit Logs & Security Hardening

## Audit trail
- Audit Logs page now supports text search across actor UID, entity type, entity ID, and action.
- Added entity-type filter alongside insert/update/delete filters.
- Before/after JSON is recursively redacted for keys containing password, secret, token, authorization, or API-key markers.
- Audit page text now follows the `audit.view` permission instead of claiming the page is Owner-only.
- Existing audit history currently contains 187 entries.
- Added audit coverage for `contract_signatures`.
- Added a descending `created_at` index.
- Audit table is append-only: authenticated users cannot insert/update/delete; an explicit trigger blocks updates/deletes except direct postgres maintenance.

## Access hardening
- `get_chat_contacts()` SECURITY DEFINER RPC was removed.
- Replaced it with a narrow `chat_contacts` directory table containing only UID, display name, username, role, job title, and department.
- Directory rows sync from active `app_users` records.
- RLS allows reading the directory only to active users with `chat.view`.
- Chat UI now reads the restricted directory table.
- `can_manage_codex_users()` changed to SECURITY INVOKER.
- Unused legacy `is_codex_admin_or_manager()` RPC execution was revoked.
- Internal audit/automation/secret helper functions remain non-executable by authenticated users.

## Remaining Security Advisor items
The current advisor reports:
- 11 authenticated-callable SECURITY DEFINER functions.
  - Role/identity/permission helpers are used by RLS policies and cannot be revoked without redesigning those policies.
  - Client assignment and Owner-only user-management RPCs enforce explicit permission/Owner checks before making changes.
- Leaked Password Protection remains disabled.

## Manual Auth setting still required
The available Supabase project tools do not expose the Auth leaked-password protection setting, so it was not changed from this session. Enable it in Supabase Auth password security settings:
https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

## Data safety
- No users, passwords, permissions, or business records were changed.
- No audit rows were edited or deleted.
- No sample audit events were inserted.
