# CODEX Supabase Migration Reconciliation Audit

**Date:** 2026-12-15  
**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Base:** `main` at `f41495732230497c4c1e45ed1b0b14d53cadec82`  
**Review branch:** `audit/migration-reconciliation-2026-12-15`  
**Supabase project ref:** `oogqvkespiaevnmuvozb`

## Scope and safety

This audit and source reconciliation were performed on a separate review branch. No SQL was executed against Supabase, no database data/schema/settings were changed, no migration was pushed or repaired in the remote history, and no Production deployment was made.

Social code/data/config was not changed. The existing Social scheduler migration file was deliberately left untouched because its local and remote versions differ. Leave Management is out of scope.

## Initial discrepancy on main

The initial inventory found:
- 123 migration SQL files in `main`.
- 133 migration records in Supabase.
- 13 local file entries whose versions did not match remote versions.
- 23 remote records without an exact-version local file.
- Five remote migration-name mismatches.
- A duplicate local version: `20261213210000` was used by two different SQL files.

## Source recovery

A separate existing branch, `feat/non-social-remediation-2026-12-14`, was found to contain the exact source files corresponding to the missing non-Social migrations and corrected filenames. The SQL was copied byte-for-byte from that branch; it was not reconstructed or rewritten.

Changes made only on this review branch:
- Restored **11** missing Dec-14 non-Social migration source files.
- Renamed **16** migration files to match the verified version/name history.
- Removed the 16 stale filenames after creating their corrected equivalents.
- Resolved the duplicate local version `20261213210000`.
- Added this audit document.

No migration SQL body was edited as part of the filename corrections. The 11 recovered migration files are exact copies from the identified source branch.

The recovered Dec-14 migrations cover:
- Revoking unnecessary anonymous table privileges.
- Removing dangerous authenticated table-level DDL privileges.
- Enforcing active-account checks in non-Social RLS.
- Hardening AI action review and execution.
- Enforcing CRM activity permissions.
- Enforcing client CRUD permissions.
- Restricting single and bulk client assignment.
- Enforcing WhatsApp template permissions.
- Restricting finance mutation surfaces.
- Hardening client export audit permissions.

The migration source intentionally excludes Social tables in the relevant privilege hardening steps; the Social scheduler migration itself was not changed.

## Current comparison after source reconciliation

- Migration SQL files on the review branch: **134**.
- Supabase migration records: **133**.
- Duplicate local versions: **0**.
- Same-version name mismatches: **0**.
- Remaining local-only entries: **2**.
- Remaining remote-only entries: **1**.

### Remaining local-only entries

1. `20261213170000_add_erp_view_permission.sql`

   This file is explicitly marked in its SQL comments as committed for review and not automatically applied. The live `erp.view` and `targets.view` permission keys exist, but there is no exact matching migration record for this file. Keep it pending; do not push it without a separate effect-level review.

2. `20261213220000_schedule_social_sync_securely.sql`

   This is the existing Social scheduler migration file. Its version does not match the remote record. It was deliberately left untouched to honor the Social exclusion.

### Remaining remote-only entry

- `20261213191258_schedule_social_sync_securely`

  This is the remote version corresponding by logical name to the local Social scheduler migration. The version/name mismatch is intentionally unresolved and must be handled only under a separately approved Social migration review.

### Current conclusion

The non-Social migration source history is now reconciled by exact version and name on the review branch. The remaining discrepancy is limited to:
- One intentionally pending ERP permission migration.
- One Social scheduler migration version mismatch, excluded from this work.

The repository has **not** been made safe to push automatically merely because version/name matching is clean. Before any future migration push, perform a final effect-level comparison and dry-run validation against a disposable database matching the production schema.

## Read-only live database evidence

The live catalog was queried without changing state. Sampled evidence confirms:
- The `app_users.users_select_self_or_authorized` policy exists with team-view/users-manage permission predicates.
- The three scoped client import-row policies exist.
- The weekly owner-report and Social-sync cron jobs are active.
- The `codex_private.generate_weekly_owner_report`, `public.notify_task_assignee`, `public.capture_codex_audit_log`, permission RPCs, and Social-sync secret-verification function exist.
- The `erp.view` and `targets.view` permission keys exist.
- Attendance date/status and project-financial contract/estimated/actual cost columns exist.

A material drift indicator was observed: live policies reference `private.is_active_codex_account()`, while older source migrations used `private.is_active_codex_user()`. The recovered Dec-14 migration defines and applies the active-account helper to non-Social policies. This is why live catalog state must be part of the final review, not just migration filenames.

## Next safe steps

1. Review the restored 11 SQL files and corrected filenames in the review branch.
2. Compare the affected live policy predicates, function definitions/grants, triggers, indexes, cron jobs, and Storage policies against the SQL source.
3. Validate the complete migration directory on a disposable Supabase database or local stack, with no connection to Production.
4. Decide separately whether the ERP permission migration should remain pending or be marked as already represented by an earlier change.
5. Leave the Social scheduler discrepancy unresolved until Social work is explicitly authorized.
6. Present the final review branch diff and validation results for approval.

Only after a separate explicit approval may any migration be applied to Supabase. This work does not authorize `supabase db push`, migration repair, production data/schema edits, or deployment.

## Explicit exclusions

- No Supabase migration was executed, pushed, or repaired.
- No production schema, data, or settings were modified.
- No Social code/data/config was changed.
- No Production deployment.
- Leave Management remains excluded from the CODEX feature scope.


## Approved follow-up execution — 2026-12-15

After the original reconciliation audit, the user explicitly instructed that pending non-Social SQL be applied and the attendance shift tables be created.

New live migration ledger entries verified:
- `fix_invoice_payment_integrity` — applied.
- `guard_self_attendance_checkin` — applied.
- `create_attendance_shift_tables` — applied.
- `add_erp_view_permission` — applied after confirming its `erp.view` and `targets.view` permission rows already existed with Owner/Admin/Member role grants; its inserts are idempotent.

The Social scheduler is intentionally not modified. Production already contains `schedule_social_sync_securely` at version `20261213191258`; the differently versioned local Social counterpart remains outside this execution.

The three attendance tables are present with RLS enabled: `attendance_shifts`, `attendance_shift_assignments`, and `attendance_schedule_days`. Regression SQL for finance integrity, self-check-in hardening, and shift schema passed in rollback transactions. Synthetic fixture rows were verified absent after rollback.

This follow-up does not authorize or imply a blanket `supabase db push`. No other unreviewed SQL files were applied.


## Phase 66 follow-up — migration filename alignment (2026-12-19)

A later read-only comparison against the live migration ledger found that four non-Social source files still used version prefixes different from their corresponding production ledger entries. On the Phase 66 review branch, the filenames were aligned to the exact remote versions:

- `20261213170000_add_erp_view_permission.sql` → `20261215132907_add_erp_view_permission.sql`
- `20261215130000_fix_invoice_payment_integrity.sql` → `20261215132552_fix_invoice_payment_integrity.sql`
- `20261215150000_guard_self_attendance_checkin.sql` → `20261215132553_guard_self_attendance_checkin.sql`
- `20261215170000_create_attendance_shift_tables.sql` → `20261215132658_create_attendance_shift_tables.sql`

Each new file was fetched and compared with its previous source before the old path was removed. All four file contents were identical; only filenames changed. This is a repository-only correction and did not alter the production migration ledger or execute SQL.

The Social scheduler mismatch remains untouched by design. The `20261219164505_employee_departments_and_project_contributions.sql` migration was applied successfully to Production. Its rollback-based regression test remains pending isolated execution.


### Phase 66 inventory result

After the four non-Social filename alignments, the current read-only inventory reports:

- 138 local migration SQL files.
- 137 production migration ledger records.
- 136 exact local version/name matches.
- Zero duplicate local version prefixes.
- Two local-only files: the Social scheduler source and the new employee department/project contribution migration.
- One remote-only record: the Social scheduler migration at version `20261213191258`.

The Social scheduler source/ledger discrepancy remains excluded. The employee department/project contribution migration is recorded in Production as version `20261219164505`. The inventory is evidence of filename/ledger alignment only.


## Phase 1 Production ledger reconciliation — 2026-12-25

A read-only comparison was run between the active Phase 1 branch and the live Supabase Production migration ledger after the Phase 1 database work.

- Production migration ledger: **255** entries.
- Branch migration SQL files: **255** files.
- Exact version + migration-name matches: **255**.
- Missing source entries: **0**.
- Source-only entries: **0**.
- Duplicate local version prefixes: **0**.

Four branch filenames were aligned to the versions/names already recorded in Production. The SQL contents were copied byte-for-byte; no migration body was edited and no migration was re-applied:

- `20261225142500_offline_task_status_idempotency.sql` → `20261225141538_20261225142500_offline_task_status_idempotency.sql`
- `20261225143000_move_offline_task_status_impl_private.sql` → `20261225141736_20261225143000_move_offline_task_status_impl_private.sql`
- `20261225160000_scoped_project_task_membership_handoff.sql` → `20261225133308_scoped_project_task_membership_handoff.sql`
- `20261225004319_guard_project_qa_bug_and_deployment_transitions.sql` → `20261225004319_20261225004110_guard_project_qa_bug_and_deployment_transitions.sql`

This is repository filename reconciliation only. It does not authorize a migration push or any Production schema/data change.


## Phase 1 follow-up — task initial-state guard (2026-12-25)

A read-only source/Production review found that task dependency validation ran on status UPDATE but not on INSERT. Normal Flutter task creation starts at `todo`, but a direct API caller could attempt to insert a new task already marked `in_progress` or `done`.

- Applied Production migration `20261225144751_guard_task_initial_state`.
- Added `private.guard_codex_task_initial_state()` as a trigger-only SECURITY DEFINER function with an empty search path.
- Added `trg_guard_task_initial_state` BEFORE INSERT on `public.tasks`.
- New tasks must have `status='todo'`, `started_at IS NULL`, and `completed_at IS NULL`.
- EXECUTE is revoked from PUBLIC, anon, and authenticated. Catalog verification confirmed anon/authenticated EXECUTE false and the INSERT trigger exists.
- The migration source is `supabase/migrations/20261225144751_guard_task_initial_state.sql`; a static catalog regression assertion is in `supabase/tests/task_initial_state_guard_regression.sql`.
- No task rows were inserted or modified; no synthetic Production data was created.

After this migration, the branch contains **256** SQL migration files and Production contains **256** ledger entries, with exact version/name matching and no source-only or ledger-only entries.
