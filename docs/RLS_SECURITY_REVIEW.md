# CODEX RLS and SECURITY DEFINER Review

**Date:** 2026-12-15  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Review branch:** `audit/migration-reconciliation-2026-12-15`  
**Supabase project:** `oogqvkespiaevnmuvozb`

## Scope and safety

Read-only inspection of live PostgreSQL policy/function catalogs and Supabase security findings. No SQL writes, migrations, grants, Auth settings, Storage settings, application code, or deployments were changed. Social policies were excluded from remediation consideration.

## RLS inventory

Live catalog results:
- 178 policies on non-Social public tables.
- 100 policies contain an explicit `private.is_active_codex_account()` predicate.
- 78 policies do not contain that exact predicate.
- 162 policies reference `private.has_codex_permission(...)` (overlapping count).
- 10 policies use the active-user UID helper without the permission helper (overlapping classification).
- 4 policies use the role helper.
- 3 policies directly check `is_active = true` in a related app_users lookup.
- Two policies intentionally use `USING (true)`: authenticated read of the `permissions` and `roles` reference tables. These are permission/role definitions, not user business records.

The four authorization helpers were inspected:
- `private.current_firebase_uid()` returns NULL unless `auth.uid()` maps to an active `public.app_users` row.
- `private.current_codex_role_key()` returns `disabled` unless the mapped user is active.
- `private.has_codex_permission(text)` returns false when the UID is NULL or role is disabled, then applies Owner / individual override / role permission rules.
- `private.is_active_codex_account()` independently checks for an active mapped user.

### RLS assessment

The 78 policies without the explicit active-account helper are **not automatically a vulnerability**. The majority rely on `has_codex_permission`, which itself rejects disabled/unmapped identities; others use the active UID or role helper, direct active-user checks, or expose only static reference metadata.

No blanket policy rewrite is recommended. It could break valid access patterns and would be unsafe without per-policy behavior tests. The remaining verification gap is behavioral: the disabled/unmapped identity cases have not been exercised using separate real authenticated sessions. A static catalog review cannot substitute for those tests.

## Anonymous table grants

Live privilege checks found two public-schema tables with SELECT privilege for `anon`:
- `social_account_metrics`
- `social_accounts`

Both are Social tables and are explicitly out of scope. No non-Social public table appeared in this anonymous SELECT result. No Social permissions or policies were changed.

## SECURITY DEFINER findings

Supabase currently reports 11 public SECURITY DEFINER functions executable by `authenticated`. Each was inspected in the live catalog:
- All 11 have an empty `search_path`.
- All 11 have EXECUTE granted to `authenticated`; this is why the linter reports them.
- Their bodies apply caller identity, Owner-role, or feature-permission checks before privileged operations.

Reviewed function authorization intent:
- Client assignment RPCs: active account + `clients.assign`; target must be active Member; bulk assignment checks caller visibility scope.
- Permission override / role / activation RPCs: Owner-only checks, target constraints, and audit writes.
- AI review/execution RPCs: active account + AI view/manage permissions; execution requires prior approval.
- Client Excel import: `clients.import` permission, payload validation, batch idempotency and serialization.
- Client export audit: active mapped UID and export-type-specific permission checks.
- Own profile update: active mapped profile and bounded display-name validation.

### SECURITY DEFINER assessment

The linter warning is valid as an exposure signal, but it does not prove these RPCs are exploitable. Revoking EXECUTE wholesale would break application workflows. The appropriate follow-up is to maintain the explicit checks, test negative cases for Member/Admin/Owner and disabled users, verify function ownership and dependencies, and consider moving internal-only functions out of the exposed schema only where the client does not need RPC access. Do not switch to SECURITY INVOKER blindly: several functions intentionally perform narrow writes behind explicit authorization checks.

## Other live security finding

Supabase reports leaked-password protection is disabled. Enabling it is an Auth project setting change and is intentionally not performed during this read-only review. It should be assessed and approved separately.

## Current decision

- No RLS policy change is justified by the static count alone.
- No blanket SECURITY DEFINER revoke is justified.
- No non-Social anonymous SELECT grant was identified in the inspected public tables.
- Auth leaked-password protection remains a configuration hardening item.
- Finance corrective migration remains unexecuted and unverified; it is not approved for Production.
- A disposable database was not created, per user instruction.
- Social code/data/config/policies remain untouched.
- Leave Management remains excluded.
- No Production deployment occurred.

## Next verification work without a paid environment

1. Add static source-level checks for the 11 RPCs and the 78 policies' helper dependencies.
2. Build a per-policy test matrix for Owner/Admin/Member/disabled/unmapped identities, then run it only if an existing approved non-Production database becomes available.
3. Review Storage object backup and restore mechanics separately from database backups.
4. Complete feature-by-feature implementation specifications and acceptance tests for Attendance, Gantt, Project Finance, Knowledge Base, generic Workflow, Employee Workspace, and Backup & Recovery.

This report records inspection findings only; it is not a security certification or a successful runtime test.
