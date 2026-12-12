# Supabase Migration Reconciliation

Last checked: 2026-12-12
Project: `oogqvkespiaevnmuvozb`
Branch: `feat/full-audit-remediation-dec-2026`
Owner decision: no separate Supabase staging project; social account linking remains deferred.

## Verified production state

- Supabase project status: `ACTIVE_HEALTHY`.
- Applied migration history: **99** versions; latest version: `20261212163731`.
- Branch migration files: **104**.
- The 7 core remediation migrations were applied to production after explicit Owner approval, followed by the policy-consolidation migration `20261212000625_merge_clients_insert_permission_policies.sql`.
- The seven core migrations cover Excel-import permissions, profile-name update RPC, client assignment RPC, private chat attachments, imported-lead phone verification reset, nullable client phone, and SECURITY DEFINER search-path hardening.
- The policy migration merges the two `clients` INSERT policies into one while preserving the effective permission rule (`clients.import` OR `clients.manage`) and creator ownership check.
- Finance hardening (`20261212010409` and `20261212010435`) requires active users and `finance.manage` for payment/expense mutations; INSERT enforces `created_by_uid = current_firebase_uid()`, while UPDATE preserves finance-manager access and immutable creator audit fields are enforced by triggers.
- Project-financial policies require an active user, the relevant finance permission, and a valid related project row.
- Migration `20261212011922_protect_existing_owner_role.sql` prevents changing an existing Owner's role and locks the target user row during role changes.
- Migration `20261212012036_serialize_owner_deactivation_guard.sql` added ordered Owner-row locking for the last-Owner check. A subsequent review identified that taking the target row lock before the ordered set could still create a deadlock under simultaneous deactivation requests.
- Migration `20261212153516_serialize_owner_deactivation_with_advisory_lock.sql` replaces that locking approach with a transaction-scoped advisory lock acquired before caller/target row locks on deactivation. It serializes deactivation attempts, then rechecks the caller and target state; repeated requests that do not change state return without creating duplicate audit entries. Read-only verification confirmed the advisory lock, empty search path, SECURITY DEFINER status, and intended EXECUTE ACL.
- Post-change read-only verification confirmed the payment, expense, and project-financial policies, both immutable-creator triggers, and migration history through version `20261212012805`.
- Migration `20261212012805_harden_bulk_client_assignment_scope.sql` hardens the bulk client assignment RPC: it checks active caller status and permission, locks only non-archived target clients in stable ID order, closes assignment history only for eligible clients, and creates history rows only for client rows actually updated. This prevents archived clients from having their current assignment silently closed by a bulk request containing their IDs. The function remains `SECURITY DEFINER` with empty search path and the existing authenticated/service-role EXECUTE ACL.
- Performance advisor currently reports **111 informational unused-index observations**. These are not automatically dropped: usage statistics are currently zero for sampled business tables, and removing indexes without representative workload evidence can harm queries and foreign-key operations.
- A live catalog audit found **no foreign-key constraint lacking a supporting leading-column index**.
- Two potential duplicate/overlapping indexes were identified for later workload review: `employee_attendance_employee_idx` overlaps the unique `employee_attendance_one_record_per_day` index; `social_campaign_metrics_date_idx` overlaps the unique `social_campaign_metrics_campaign_id_metric_date_key` index. Neither was dropped. The social index is additionally left untouched because social-account work is deferred.
- Migration `20261212153358_allow_client_assigners_to_read_directory.sql` adds a separate SELECT policy on `chat_contacts` for active users with `clients.assign`, while retaining the existing `chat.view` policy. This fixes the client assignment picker dependency without exposing chat messages or attachments. Post-apply read-only checks confirmed RLS remains enabled, both SELECT policies are present with their separate permission predicates, and `authenticated` retains SELECT access.
- Migration `20261212153729_enforce_client_assignment_rpc_boundary.sql` changes `guard_client_assignment_fields()` to `SECURITY INVOKER` with an empty search path and adds a `BEFORE INSERT OR UPDATE` guard. Authenticated direct inserts/updates cannot change `assigned_to_user_id`; only the approved definer RPCs or trusted backend roles can do so. This keeps the client row and `client_assignments` history synchronized. Read-only verification confirmed the trigger is enabled, the function is invoker-security with an empty search path, and both assignment RPCs are owned by `postgres` and remain `SECURITY DEFINER`.
- No intentional business records were modified by these schema changes.

- Migration `20261212154428_consolidate_chat_contacts_read_permissions.sql` consolidates the `chat.view` and `clients.assign` SELECT access paths on `chat_contacts` into the existing `chat_contacts_select` policy. This removes the duplicate permissive-policy performance warning while preserving access only for active users with at least one of the two permissions. Post-apply verification confirmed one SELECT policy remains with both predicates.

- Migration `20261212161851_harden_remaining_definer_search_paths.sql` hardened nine additional internal SECURITY DEFINER routines to use `pg_catalog, public, pg_temp`, and the infrastructure cron-secret verifier to use `pg_catalog, public, vault, pg_temp`. Catalog verification confirmed all SECURITY DEFINER routines now have an explicit safe search_path; authenticated/anon EXECUTE grants were not broadened or revoked.

## Latest application/database cross-audit

- The single-client assignment UI calls `assign_client_to_user`; the RPC checks `clients.assign` and an active target account, then updates the assignment-history table and the client row under a client-row lock.
- The single-client RPC currently accepts any active CODEX account as an assignee, while the bulk RPC currently restricts the assignee to an active `member`. This difference is documented but not changed: no product rule or UI test currently proves that Owner/Admin accounts must be excluded from single assignment.
- The assignment picker reads `public.chat_contacts`. Its current SELECT policy requires `chat.view`, while the UI exposes the picker based on `clients.assign`. Because Owner-defined permission overrides can grant `clients.assign` without `chat.view`, the picker can fail for a user who is allowed to assign clients but not allowed to open chat. This is a confirmed permission-coupling defect to fix in a dedicated migration/API boundary, after regression coverage is added. No production policy was changed in this review.
- The picker reads a team directory table containing employee identity/work metadata; any policy change must be narrowly limited to active users with `clients.assign` and must not expose chat messages or attachments.
- The client edit form includes the current assignee in its normal save payload but does not change assignment ownership; the new trigger permits that unchanged value and blocks a direct ownership change. Assignment changes use the dedicated RPC, which maintains `client_assignments` history.
- Manual regression scripts now include `supabase/tests/client_assignment_directory_rls.sql` for independent `clients.assign` versus `chat.view` access, `supabase/tests/owner_deactivation_guard.sql` for Owner deactivation safeguards, and `supabase/tests/client_assignment_rpc_boundary.sql` for blocking direct assignment writes while preserving the approved RPC. None has been executed; they require a disposable database. The existing assignment test still does not cover bulk assignment with archived client IDs.

## Remaining local-only migrations

The following five migrations remain pending because the Owner deferred Facebook, Instagram, and TikTok account linking. Do not apply them until that work is resumed and reviewed:

- `20261211006000_phase59_social_intelligence_foundation.sql`
- `20261211007000_phase60_social_oauth_security.sql`
- `20261211008000_phase60_social_metric_semantics.sql`
- `20261211009000_phase60_allow_valid_engagement_rates.sql`
- `20261211010000_phase60_fix_provider_post_upsert_index.sql`

## Security findings and boundaries

- The latest advisor reports 13 authenticated-callable `SECURITY DEFINER` functions. Inspection confirmed the exposed functions are permission/identity helpers used by RLS or guarded application RPCs. Their EXECUTE grants are limited to `authenticated` and `service_role`; no blanket revocation was applied because it could break RLS evaluation or supported workflows.
- The role-management RPC prevents changing an existing Owner's role. Owner deactivation now serializes all deactivation attempts with a transaction-scoped advisory lock before reading caller/target state, preventing simultaneous Owner deactivation requests from passing stale checks or taking target locks in conflicting order.
- Bulk client assignment now excludes archived clients from both assignment-history closure and reassignment; runtime authenticated workflow testing remains outstanding.
- Search paths for the reviewed helper and mutation functions are hardened to the empty search path, with schema-qualified object references.
- The `get_codex_api_integration_secret` function is restricted to `service_role`; it is not callable by authenticated users.
- Leaked Password Protection remains disabled by explicit Owner decision. Enable it later in Supabase Auth settings when that deferred security task is resumed.
- Security warnings remain documented for a planned schema/API-boundary redesign and regression tests.

## Verification limits

- Database migration application and read-only post-change checks succeeded for both latest migrations. The new manual SQL regression scripts were added but not executed.
- These checks do not prove full app-level behavior. Authenticated workflow tests, Flutter tests, and Web/Windows builds still need a working CI runner and a non-production database test path.
- No separate staging project was created. Do not use production as a substitute for staging when testing unrelated or unreviewed migrations.
- No merge, app production deployment, or Edge Function deployment was performed.

## Reconciliation rules

1. Check the live migration history before any new rollout.
2. Match every applied version to exactly one local migration filename.
3. Never use `--include-all` or migration repair to conceal a mismatch.
4. Keep the five social migrations pending while social linking is deferred.
5. Run schema and permission checks after each approved migration; run end-to-end app tests before declaring the feature complete.


## Latest verified snapshot — 2026-12-12 16:24 UTC

- Production has **98 applied migration versions**; latest version is `20261212163056`.
- Branch SQL migration files: **103**.
- Migration `20261212162356_revoke_anon_public_function_execution.sql` removes `EXECUTE` for `anon` and inherited `PUBLIC` on 12 public-schema invoker functions. Explicit `authenticated` and `service_role` execution remains. No function bodies, table rows, or app business data were changed.
- Post-apply verification: **0** public tables without RLS; **0** public SECURITY DEFINER functions without explicit search_path; **0** anon-executable public functions; **0** duplicate permissive policy groups.
- Security Advisor still reports 13 authenticated-callable SECURITY DEFINER routines (permission/RLS helpers and guarded app RPCs) and the previously deferred Leaked Password Protection warning. Do not blanket revoke authenticated execution; finish per-function app-callsite review and isolated regression tests first.
- Performance Advisor still reports 111 informational unused-index observations. No indexes were dropped.
- This migration does not resolve the app-level test/build gap. No staging project was created; no PR merge, app deployment, or Edge Function deployment occurred.


## User-role and permission concurrency hardening — 2026-12-12

- Production migration version **20261212162801** is recorded as applied; matching branch file: `supabase/migrations/20261212162801_serialize_permission_override_role_changes.sql`.
- `set_codex_user_permission` now locks the target `app_users` row before validating active/non-Owner status and writing an override. `set_codex_user_role` already takes the same row lock; the shared lock serializes role promotion against permission changes.
- `clear_codex_user_permission` now locks the target row before checking Owner status and deleting an override, preventing a concurrent role promotion from racing that check.
- `set_codex_user_role` now rejects NULL/blank/unsupported role values explicitly; permission update/clear RPCs reject missing/blank permission keys, and the update RPC rejects NULL boolean values.
- Post-apply catalog verification confirmed all three remain SECURITY DEFINER with empty search_path; EXECUTE remains available to authenticated/service_role and unavailable to anon. Existing public tables remain fully RLS-enabled.
- These changes do not change the 13 authenticated-callable SECURITY DEFINER advisor findings; those need API-schema boundary design because the helper RPCs are called by RLS policies. No blanket revocation was attempted.
- Owner-authenticated SQL workflow tests and a two-session concurrency regression test remain unexecuted because no isolated non-production database is authorized/available.


## Active-session and import-row RLS hardening — 2026-12-12

- Production migration **20261212162947** adds an explicit active-CODEX-user requirement to ownership-based policies on `employee_attendance`, `knowledge_articles`, `ai_action_logs`, and `support_tickets`. The prior policy expressions included direct `auth.uid()` ownership branches; disabled users with a still-valid Auth session could continue to reach those branches. The revised policies use `is_active_codex_user()` and `current_firebase_uid()`.
- Production migration **20261212163056** replaces the legacy role-name policies on `client_import_rows` with `clients.import` permission checks, active-user checks, and batch ownership scoping. Users can access rows only for their own import batches, unless they also hold `clients.view_all`.
- Post-apply policy inspection confirmed the eight active-session policy expressions and the three scoped import-row policies are present. Global catalog checks still report zero public tables without RLS, zero anon-executable public functions, zero SECURITY DEFINER routines without search_path, and zero duplicate policy groups.
- Runtime negative tests using a disabled account and cross-user import batches remain unexecuted; no isolated non-production database is currently available or authorized. Do not use production for destructive impersonation tests.


## Migration filename reconciliation — verified 2026-12-12

- Compared the live 98-version Supabase migration history against every SQL migration file on `feat/full-audit-remediation-dec-2026`.
- Found seven applied core migrations whose local files used older, non-matching version prefixes. Renamed those files to the exact applied production version prefixes without changing their SQL contents. This prevents the CLI from treating already-applied schema changes as new pending migrations.
- Final comparison: **98/98 applied versions have a matching local migration file**. The only five local migrations without a matching applied version are the deliberately deferred social migrations listed above. No other pending migration remains.


## Internal authorization helpers moved out of the exposed API schema — 2026-12-12

- Applied production migration **20261212163731**; matching branch file: `supabase/migrations/20261212163731_move_internal_auth_helpers_to_private_schema.sql`.
- Moved six internal authorization/identity helpers from `public` to the non-exposed `private` schema: `current_codex_role`, `current_codex_role_key`, `current_firebase_uid`, `has_codex_permission`, `is_active_codex_user`, and `is_assigned_client`.
- Updated dependent function bodies and RLS policy dependencies. Catalog verification found **196 public RLS policies** now calling the private helpers, zero remaining references to the old public helper names, and all six helpers executable by `authenticated` while inaccessible to `anon`.
- The Security Advisor's authenticated-callable SECURITY DEFINER warning count fell from **13 to 7**. The remaining seven are guarded application RPCs confirmed in `UserManagementRepository` / `ClientsRepository`: `assign_client_to_user`, `assign_clients_bulk`, `clear_codex_user_permission`, `set_codex_user_active`, `set_codex_user_permission`, `set_codex_user_role`, and `update_own_profile_name`. Their authenticated EXECUTE grants remain because the app calls them; each performs its own authorization/ownership validation.
- Post-apply checks: 6 private SECURITY DEFINER helpers; 0 anon execution on those helpers; 7 public authenticated-callable SECURITY DEFINER functions; 0 public tables without RLS; 0 anon-executable public functions; 0 public SECURITY DEFINER functions without explicit search_path; 0 duplicate policy groups.
- With no JWT in the SQL editor context, private helper smoke checks returned `current_uid=NULL`, `active=false`, `role=disabled`, and `users.manage=false`, as expected for an unauthenticated context. This is not a substitute for Owner/Admin/Member API tests.
- Leaked Password Protection remains deferred. End-to-end user-context tests and Web/Windows/Flutter builds remain outstanding; no PR merge or app/Edge Function deployment occurred.


## Social database foundation applied — 2026-12-12 16:49 UTC

- Applied all five previously pending Social Intelligence/OAuth migrations to production. Their applied versions are **20261212164737**, **20261212164744**, **20261212164749**, **20261212164750**, and **20261212164751**.
- The first migration was adjusted before application to call the internal authorization helpers in the new non-exposed `private` schema, not the old `public` names.
- Added two follow-up hardening migrations: **20261212164817** creates explicit `service_role`-only RLS policies on OAuth state/token-reference tables; **20261212164909** adds covering indexes for the new OAuth and post-metrics foreign keys.
- Production now has **106 applied migration versions**. The branch has **106 SQL migration files**. A full version comparison confirms **106/106 exact matches**, with **zero pending local migrations** and **zero unmatched production versions**.
- New social tables: `social_provider_connections`, `social_account_insights_daily`, `social_post_metrics_daily`, `social_sync_runs`, `social_oauth_states`, and `social_provider_token_refs`. All have RLS enabled.
- OAuth state and Vault token-reference tables have no anon/authenticated table grants; explicit RLS policies permit only `service_role`. Token storage/retrieval functions are SECURITY DEFINER with `pg_catalog, public, vault, pg_temp` search_path and EXECUTE only for `service_role`.
- Authenticated users can read social connection/metrics/sync rows only through active-user + `social.view` policies. No client-side write grants were added to the new tables.
- Added metric basis semantics (`daily_period` vs `lifetime_snapshot`), kept engagement rate non-negative without imposing an invalid upper bound, and corrected provider post identity uniqueness for upsert.
- Post-apply checks: zero public tables without RLS; zero anon-executable public functions; zero public SECURITY DEFINER routines without explicit search_path; zero duplicate permissive policy groups; zero unindexed foreign keys reported by the latest Performance Advisor; zero anon/authenticated access to OAuth state/token-reference tables.
- Existing social account records: **1** (Instagram); social posts: **0**; provider connection rows: **0**; OAuth states: **0**; Vault token-reference rows: **0**. No social account was connected, no token was created, and no existing business records were altered.
- These migrations install the database foundation only. Meta/TikTok credentials, OAuth Edge Functions, scheduled sync jobs, and app deployment remain unconfigured/un-deployed. No PR merge or app/Edge Function deployment occurred.
- Remaining Security Advisor warnings: seven authenticated-callable guarded application RPCs and Owner-deferred Leaked Password Protection. Performance Advisor still reports informational unused-index observations (120); no indexes were dropped based on that observation alone.


## Phase 1 live database audit — 2026-12-12

This current read-only audit supersedes the older snapshot counts and social-pending statements above.

- Project is `ACTIVE_HEALTHY`, PostgreSQL 17.12.
- Production migration history: **106** applied versions, latest `20261212164909`.
- **70/70** public base tables have RLS enabled; 204 public policies; zero public tables without a policy.
- 126/126 public foreign keys have valid supporting leading-column indexes; zero invalid indexes; zero unvalidated public constraints.
- 63 non-internal public triggers, all enabled.
- 43 public functions; zero anon-executable SECURITY DEFINER functions; zero public SECURITY DEFINER functions without explicit search_path; seven authenticated-callable SECURITY DEFINER RPCs remain.
- No public views/materialized views.
- Four private Storage buckets and 12 Storage policies.
- Three active cron jobs; latest run for each succeeded. Infrastructure monitor job has repeated successful five-minute runs.
- Seven installed extensions.
- Three CODEX app profiles versus five Auth users; two confirmed, non-anonymous, non-SSO Auth users do not have a matching app profile. No records were changed; investigate before any cleanup.
- Health Advisor returned no issues. Security Advisor returned the seven guarded authenticated-callable RPC warnings and the Owner-deferred Leaked Password Protection warning.
- Seven overlapping/same-key index groups need workload review. No index was dropped.
- This phase was read-only; no database schema or business data was changed.

Next: reconcile all 106 live migration versions against branch filenames; investigate the two unmatched Auth accounts; perform RPC authorization tests on an isolated non-production database; review index groups using workload evidence. Do not delete accounts or indexes speculatively.


## Phase 1 follow-up — migration, Auth mapping, and RPC callsite review (2026-12-12)

### Exact migration reconciliation — completed read-only

- Re-read the live Supabase migration history and enumerated the complete Git tree on `feat/full-audit-remediation-dec-2026`.
- Production: **106** migration versions; branch: **106** SQL migration files; **106 unique local version prefixes**.
- Exact comparison result: **106/106 matches**, **0 production versions missing locally**, **0 local-only versions**, and **0 duplicate local version prefixes**.
- Latest applied migration remains `20261212164909_social_oauth_and_metrics_foreign_key_indexes`.
- This confirms the current branch is synchronized with the live migration ledger. Do not use older statements in this document that describe 98/99 applied versions or five pending social migrations.

### Two Auth accounts without CODEX profiles — investigated, not modified

- Both unmatched records are confirmed, non-anonymous, non-SSO email-provider Auth accounts created on **2026-11-26**, approximately 37 seconds apart.
- The first has a recorded last sign-in on **2026-12-05**. The second has **no recorded sign-in**.
- Neither record carries the current CODEX username-provisioning metadata; both have ordinary email-provider metadata.
- The current `codex-create-user` Edge Function first authenticates an active Owner, creates an Auth user with `codex_username_password` app metadata, inserts the matching `app_users` profile, and rolls back the Auth user if profile insertion fails. No `auth.users` insert trigger currently provisions CODEX profiles automatically.
- These facts show the two accounts do not follow the current managed-provisioning path, but do not establish whether they are legacy test accounts, intentional Auth-only accounts, or abandoned setup attempts. **No Auth user or app profile was changed or deleted.** Owner identity/intent confirmation is still required before cleanup.

### Seven authenticated SECURITY DEFINER RPCs — reviewed

All seven live functions were read from PostgreSQL and their ACLs checked. Each has an empty `search_path`; all deny `anon` execution and allow `authenticated`/trusted `service_role` execution. Their SECURITY DEFINER status is intentional for the current guarded RPC boundary; do not blanket revoke them.

- `assign_client_to_user(uuid,text)`: called by `ClientsPage._assignClient`; requires an active caller with `clients.assign`, validates the target is an active CODEX account, locks the client row, and updates both the client and assignment-history records.
- `assign_clients_bulk(uuid[],text,text)`: requires an active caller with `clients.assign`; target must be an active `member`; locks eligible clients in stable order and excludes archived clients from assignment/history changes. No direct invocation was found in the Dart callsites inspected in this pass; retain the RPC until a full repository callsite/build audit proves it is unused.
- `set_codex_user_role(text,text)`: called by `UserManagementRepository.setRole`; Owner-only, prevents self-role changes and changes to an existing Owner, permits only Admin/Member, locks the target row, and audits changes.
- `set_codex_user_active(text,boolean)`: called by `UserManagementRepository.setActive`; Owner-only, prevents self-deactivation, serializes deactivation with an advisory transaction lock, protects the last active Owner, locks the target row, and audits changes.
- `set_codex_user_permission(text,text,boolean)` and `clear_codex_user_permission(text,text)`: called by `UserManagementRepository.setOverride/clearOverride`; Owner-only, prevent self-overrides, validate permission keys, lock target rows against concurrent role changes, and audit mutations. Setting an override requires an active non-Owner target.
- `update_own_profile_name(text)`: called by `ProfilePage._saveDisplayName`; requires an authenticated active profile and updates only the caller's own validated display name.

### Assignment-role discrepancy — confirmed and unchanged

- Single-client assignment currently permits any active CODEX account as assignee, while bulk assignment restricts assignees to active Members.
- The current single-client picker loads the active team directory and exposes all returned roles; the RPC independently enforces active-account status.
- This is a product-rule inconsistency, not enough evidence to choose a new rule. No SQL, UI, role, or assignment data was changed. Resolve the intended rule before changing either path.
- Existing manual SQL tests for assignment/RLS boundaries are still unexecuted. No production impersonation or destructive test was run.

### Remaining safe next work

1. Obtain Owner confirmation for the two legacy Auth-only accounts before any deletion or profile creation.
2. Decide whether single assignment should allow active Admin/Owner targets or match bulk assignment's Member-only rule.
3. Prepare and run authenticated Owner/Admin/Member, disabled-user, and concurrency regression tests only in an approved isolated non-production database path. No separate staging project is authorized.
4. Continue the seven overlapping-index review using full index definitions and workload evidence; do not drop indexes based only on unused-index counters.
5. Keep Leaked Password Protection deferred. Keep PR #23 unmerged; no app or Edge Function deployment is authorized by this phase.


## Phase 1 follow-up — index overlap and workload review (2026-12-12)

### Evidence collected

- Supabase Performance Advisor currently reports **120 INFO-level unused-index observations**. This is a candidate list, not a deletion instruction.
- PostgreSQL database statistics were last reset **2026-11-13 21:18 UTC**. Index scan counters therefore cover a finite window, but cannot prove that a rarely used index is unnecessary for infrequent workflows, foreign-key cascades, or future features.
- Health Advisor returned no findings.
- The seven tables examined directly have current row counts: `automation_runs` 0; `client_assignments` 0; `employee_attendance` 0; `social_campaign_metrics` 0; `social_post_metrics_daily` 0; `social_posts` 0; `weekly_owner_report_files` 4.
- No exact duplicate index definitions were found by the catalog comparison. Three high-confidence *structural overlap candidates* were found where a non-unique B-tree index has the same key columns as a unique constraint/index, differing only in sort direction. All compared key columns are NOT NULL, so the unique B-tree can be scanned backward for the opposite order:
  1. `employee_attendance_employee_idx(employee_uid, work_date DESC)` overlaps `employee_attendance_one_record_per_day(employee_uid, work_date)`.
  2. `social_campaign_metrics_date_idx(campaign_id, metric_date DESC)` overlaps `social_campaign_metrics_campaign_id_metric_date_key(campaign_id, metric_date)`.
  3. `social_post_metrics_daily_post_idx(social_post_id, metric_date DESC)` overlaps `social_post_metrics_daily_social_post_id_metric_date_key(social_post_id, metric_date)`.
- The three unique indexes are required for their uniqueness constraints and must remain. The three non-unique counterparts are review candidates only. The two social tables currently have zero rows and social provider sync is not configured, so their live usage counters cannot validate future query workload.
- Other nearby indexes were checked and are not duplicates merely because they share a leading column:
  - `employee_attendance_date_idx(work_date DESC)` supports date-only queries and is not covered by the employee/date composite unique index.
  - `social_post_metrics_daily_date_idx(social_account_id, metric_date DESC)` and `social_post_metrics_daily_post_account_fk_idx(social_post_id, social_account_id)` support different query/FK shapes.
  - `weekly_owner_report_files` has a full `report_id` index for its FK plus partial unique indexes for aggregate and employee rows; the partial unique indexes do not replace the full FK index.
  - `client_assignments` has separate historical/current assignment and FK access paths; the partial current-assignment index does not replace the full `client_id` FK index.
  - `automation_runs_queue_idx` is a partial queued-work index; it is not treated as redundant with the full status/time index without checking queue query plans and workload.
- No index was dropped, altered, or rebuilt. No migration was created or applied in this review.

### Index decision

- **Do not drop any of the three overlap candidates yet.** Before removal, inspect application query patterns and scheduled jobs, collect representative production workload/EXPLAIN evidence after the relevant features contain data, and verify constraint/FK dependencies. For social indexes, wait until provider sync and analytics queries are actually exercised.
- Keep all FK-supporting indexes unless a replacement is proven to cover the complete FK column sequence and delete/update paths.
- Revisit the 120 Advisor observations only after representative feature usage has occurred; low-volume and newly created tables make current "unused" signals particularly weak.
