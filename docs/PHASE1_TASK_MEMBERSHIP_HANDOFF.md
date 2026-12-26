# Production fix record — project task membership handoff

**Date:** 25 December 2026  
**Branch:** `codex/phase1-core-redesign-ai-foundation`  
**Production project:** `oogqvkespiaevnmuvozb`

## Change

Migration `20261225160000_scoped_project_task_membership_handoff.sql` was added to the branch and applied to Production. Supabase recorded the applied migration as `20261225133308_scoped_project_task_membership_handoff`.

The public `create_codex_project_task_atomically(uuid, jsonb)` RPC remains **SECURITY INVOKER**. Two private SECURITY DEFINER helpers perform only narrowly scoped privileged operations:

- `private.lock_codex_project_for_task_creation(uuid)` locks and reads the target project while requiring an active account, `tasks.manage`, and either team task-management permission or project ownership/membership.
- `private.add_codex_task_assignee_to_project(uuid, uuid, text)` adds only the employee assigned to a task created by the current caller in that same project. It requires an active account plus `tasks.manage` and `tasks.manage_team`.

Both helpers use an empty search_path, are executable by authenticated users, and are not executable by anon. The membership handoff happens after task insertion so the helper can validate the exact task/project/assignee/creator relationship. No broad `projects.manage` permission was granted.

## Verification evidence

- Production migration list contains the new `scoped_project_task_membership_handoff` entry.
- Catalog verification confirms the public RPC is SECURITY INVOKER.
- Both private helpers are SECURITY DEFINER with authenticated EXECUTE and no anon EXECUTE.
- Production currently has no project/task records for end-to-end employee acceptance, so this change is catalog-verified but not claimed as a real employee-session workflow test.

## Still-open Phase 1 gates

- Sales employees still lack a dedicated narrow create-own sales permission. The existing `sales.manage` is broader than the desired own-record workflow; do not silently grant it or reuse `sales.view` as a write permission.
- No active Employee/Member sessions exist in Production for role-by-role acceptance.
- No Production sales-to-cash or project/task records exist for real workflow acceptance.
- Backup retention and a successful restore drill are not evidenced; no test environment was created.
- Leaked Password Protection remains disabled and requires a separate Auth configuration decision.
- Visual acceptance across physical device sizes and Arabic/English RTL/LTR remains outstanding.
- Offline/sync remains a separate architecture gap; the application is online-only.

This record does not authorize PR merge or Vercel Production deployment.
