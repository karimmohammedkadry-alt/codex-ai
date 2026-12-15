# CODEX Supabase Migration Reconciliation Audit

**Date:** 2026-12-15  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Base branch:** `main`  
**Base commit:** `f41495732230497c4c1e45ed1b0b14d53cadec82`  
**Review branch:** `audit/migration-reconciliation-2026-12-15`  
**Supabase project ref:** `oogqvkespiaevnmuvozb`

## Scope and safety

This is a read-only reconciliation audit. No SQL was applied, no Supabase data/schema/settings were changed, and no migration was pushed. The review branch was created from the recorded main commit. Production remains untouched.

## Inventory result

- SQL migration files in `supabase/migrations` on the review branch: **123**.
- Migration records returned by Supabase `list_migrations`: **133**.
- Local versions not found in the remote history by exact version: **13 file entries**.
- Remote versions with no local file using the same version: **23 records**.
- Same-version name mismatches: **5 records**.
- Duplicate local version: **20261213210000** appears in two different SQL files.

The counts above are version-based comparisons, not proof that every missing file represents an unapplied schema change. Several local/remote entries appear to be the same logical migration recorded under different timestamps.

## Exact duplicate local version

Both files use version `20261213210000`:
- `20261213210000_merge_duplicate_select_policies_phase63.sql`
- `20261213210000_reduce_infrastructure_heartbeat_audit_noise.sql`

This collision must be resolved in source history before any future migration push. Do not guess a replacement version or edit Supabase's migration history until the intended applied order is verified.

## Local-only version entries

- `20261213170000_add_erp_view_permission.sql`
- `20261213174000_allow_managers_to_read_managed_project_records.sql`
- `20261213175500_allow_task_managers_to_read_managed_tasks.sql`
- `20261213193000_allow_target_managers_to_read_team_targets.sql`
- `20261213193200_respect_team_permission_overrides_for_user_directory.sql`
- `20261213194500_prevent_duplicate_pending_target_updates.sql`
- `20261213200000_include_attendance_in_weekly_owner_reports.sql`
- `20261213201500_secure_and_deduplicate_task_assignment_notifications.sql`
- `20261213203000_align_weekly_owner_report_with_workweek.sql`
- `20261213210000_merge_duplicate_select_policies_phase63.sql`
- `20261213210000_reduce_infrastructure_heartbeat_audit_noise.sql`
- `20261213213000_restrict_task_notification_trigger_function.sql`
- `20261213220000_schedule_social_sync_securely.sql`

Ten of these have logical-name matches in remote records under different version numbers. The ERP permission migration has no exact version match in the returned remote history and requires an effect-level check. The duplicate timestamp requires source-history repair.

## Remote-only records

There are 23 remote version records with no exact-version local file:
- 10 records appear to correspond by logical migration name to local files listed above, but with different timestamps.
- 13 later records dated 2026-12-14 have no matching local migration file by version or name in the current repository inventory:
  - `revoke_anon_table_privileges`
  - `revoke_authenticated_table_ddl_privileges`
  - `enforce_active_account_in_non_social_rls`
  - `harden_ai_action_review_and_execution`
  - `enforce_crm_activity_permissions`
  - `enforce_client_crud_permissions`
  - `restrict_single_client_assignment_to_members`
  - `scope_bulk_client_assignment_to_visible_clients`
  - `enforce_whatsapp_template_permission`
  - `restrict_finance_mutation_surfaces`
  - `harden_client_export_audit_permissions`
  - Plus two version/name alignment cases in the Dec-13 set: `merge_duplicate_select_policies_phase63` and `restrict_task_notification_trigger_function` are among the ten logical-name matches, not additional missing source files.

The 13 Dec-14 migrations are recorded in Supabase but their SQL source is absent from the current `supabase/migrations` directory. Their exact SQL must be recovered from Git history, deployment artifacts, or a verified source backup before the repository can be considered reproducible.

## Same-version name mismatches

The following remote records have the same version as a local file but a different recorded name:
- `20261212162356`: remote name `20261212170000_revoke_anon_public_function_execution`
- `20261212162801`: remote name `20261212170000_serialize_permission_override_role_changes`
- `20261212162947`: remote name `20261212170000_require_active_user_in_ownership_rls`
- `20261212163056`: remote name `20261212170000_scope_client_import_rows_by_permission`
- `20261212163731`: remote name `20261212164000_move_internal_auth_helpers_to_private_schema`

These records need a provenance review. Version identity and SQL content must be reconciled independently; names alone are not enough to infer equivalence.

## Live database evidence sampled read-only

The live catalog confirms some important migration effects are present:
- The `app_users.users_select_self_or_authorized` policy exists with the team-view/users-manage permission predicates.
- The three scoped client import-row policies exist.
- The weekly owner-report and social-sync cron jobs are active.
- The `codex_private.generate_weekly_owner_report`, `public.notify_task_assignee`, `public.capture_codex_audit_log`, permission RPCs, and social-sync secret verification function exist.
- The `erp.view` and `targets.view` permission keys exist.
- Attendance date/status and project-financial contract/estimated/actual cost columns exist.

Important drift indicator: live policies reference `private.is_active_codex_account()`, while some current local migration SQL references `private.is_active_codex_user()`. This shows that comparing only migration names or versions is insufficient; actual SQL definitions and current catalog state must be examined.

## Required next reconciliation steps

1. Recover the exact SQL source for the 13 Dec-14 remote-only migrations from authoritative Git history/artifacts. Do not recreate them from names.
2. Trace the ten logical-name matches whose timestamps differ and verify their contents against the corresponding remote schema/function/policy effects.
3. Resolve the duplicate local version `20261213210000` by reconstructing the intended original chronology from commits and remote history.
4. Review the five same-version name mismatches and determine whether the remote name field is malformed or the repository filename changed after application.
5. Compare all affected SQL effects against the live PostgreSQL catalog, including policy predicates, function definitions/grants, triggers, indexes, cron jobs, and Storage policies.
6. Produce a deterministic, reviewed source migration history and a safe reconciliation plan.
7. Only after review and explicit approval, consider source-only repairs on this branch. Any database migration execution remains a separate approval and is not authorized by this audit.

## Explicit exclusions

- No `supabase db push`, migration repair, SQL execution that changes state, schema edits, or data edits.
- No changes to Social code/data/config.
- No Production deployment.
- Leave Management is excluded from the CODEX feature scope.
