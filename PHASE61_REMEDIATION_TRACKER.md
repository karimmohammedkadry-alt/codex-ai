# CODEX — Remediation Tracker

Date: 2026-12-12
Repository: `karimmohammedkadry-alt/codex-ai`
Branch: `feat/full-audit-remediation-dec-2026`
PR: #23 (open, draft, unmerged)

## Current verified production state

- Supabase project `oogqvkespiaevnmuvozb` is `ACTIVE_HEALTHY`.
- Production migration history: **99 applied versions**, latest `20261212163731`.
- Branch contains **104 SQL migration files**.
- The latest four approved production migrations:
  - `20261212153358_allow_client_assigners_to_read_directory.sql`: adds a separate SELECT policy for active users with `clients.assign` on the employee directory table `public.chat_contacts`; preserves the existing `chat.view` policy.
  - `20261212153516_serialize_owner_deactivation_with_advisory_lock.sql`: serializes deactivation attempts with a transaction-scoped advisory lock before checking caller and target state; preserves Owner-only checks, last-Owner protection, audit logging, and empty search_path.
- Migration `20261212154428_consolidate_chat_contacts_read_permissions.sql` merges the `chat.view` and `clients.assign` read paths into the existing `chat_contacts_select` policy, removing the duplicate permissive policy without broadening access beyond active users holding either permission. Read-only verification confirmed exactly one authenticated SELECT policy remains and both permission predicates are present.
- Read-only verification of `set_codex_user_active` confirmed `SECURITY DEFINER`, empty search_path, expected authenticated/service_role ACL, and advisory-lock call.
- Migration `20261212153729_enforce_client_assignment_rpc_boundary.sql` changes `guard_client_assignment_fields()` to `SECURITY INVOKER` with an empty search path, and blocks authenticated direct inserts/updates that change `assigned_to_user_id`; the approved definer assignment RPCs and trusted backend roles remain able to change it.
- No intentional production business records were modified by these schema changes.
- Finance hardening, client assignment hardening, Owner role protection, private chat attachment storage, import permission hardening, and other previously documented remediations remain applied; see `supabase/MIGRATION_RECONCILIATION.md`.

## Outstanding security and performance findings

- Supabase Security Advisor currently reports **13** authenticated-callable `SECURITY DEFINER` functions. These are a mix of identity/permission helpers required by RLS and guarded application RPCs. Do not blanket revoke EXECUTE or switch all functions to invoker; that could break RLS and supported workflows. Continue with function-by-function API-boundary review and regression tests.
- Leaked Password Protection remains disabled by explicit Owner decision; leave it deferred.
- Performance Advisor reports **111 informational unused-index observations**. Do not drop indexes based on those observations alone; workload statistics are insufficient. A catalog audit found no foreign-key constraint without a supporting leading-column index.
- Two potentially overlapping indexes remain for future workload review; neither was dropped.
- No full authenticated workflow test, Flutter test suite, or successful Web/Windows build has been confirmed.

## Completed remediation work in this pass

9. Hardened the remaining internal SECURITY DEFINER routines' search paths. Migration `20261212161851` sets `pg_catalog` first and `pg_temp` last for nine public-only routines, and preserves the Vault schema while placing `pg_temp` last for the cron-secret verifier. Post-apply catalog verification confirmed every SECURITY DEFINER routine has an explicit search_path; authenticated/anon execute grants were unchanged.

8. Fixed the new Supabase performance finding `multiple_permissive_policies` on `public.chat_contacts` by consolidating both legitimate permission paths into one SELECT policy. Production migration `20261212154428` applied successfully; post-apply catalog verification confirmed the duplicate policy is gone. The latest advisor run no longer reports this performance warning.

1. Added a separate `clients.assign` RLS policy to `chat_contacts` so the client assignment picker no longer depends on `chat.view`. The policy is limited to active authenticated CODEX users with assignment permission and does not grant access to chat messages or attachments.
2. Added `supabase/tests/client_assignment_directory_rls.sql` covering a user with `clients.assign` but without `chat.view`, and a user with neither permission. This is a manual test script and has **not** been executed.
3. Reviewed the Owner deactivation RPC and found a lock-order risk: it locked the requested target before locking all active Owners in a stable order. Concurrent deactivation requests could deadlock even though they would not silently remove the last Owner.
4. Replaced the deactivation locking strategy with a transaction-scoped advisory lock acquired before caller/target row locks. Added a no-op return when the requested active state already matches, avoiding duplicate audit events.
5. Added `supabase/tests/owner_deactivation_guard.sql` for Owner self-deactivation protection, deactivation of another Owner while the caller remains active, and repeated no-op requests. It has **not** been executed; a two-session concurrency test is still outstanding.
6. Added `supabase/tests/client_assignment_rpc_boundary.sql` to verify that direct assignment writes are blocked while `assign_client_to_user` still updates the client and assignment history.
7. Reconciled all 98 applied production versions to exact local migration filename prefixes; only the five Owner-deferred social migrations remain pending.

## Important review findings not changed

- The single-client assignment RPC accepts any active CODEX account as an assignee; bulk assignment restricts the assignee to an active `member`. This difference remains unchanged because the intended product rule is not established by current UI or tests.
- The single-client assignment flow uses `assign_client_to_user`, which checks `clients.assign`, locks the client, and maintains assignment history. The client edit form does not directly change assignment ownership.
- The existing 13 SECURITY DEFINER advisor warnings require a planned API/schema-boundary redesign; no blanket permission changes were made.

## Environment and release boundaries

- The Owner declined a separate Supabase staging project. Do not create one or use production as a substitute for isolated end-to-end tests.
- GitHub Actions previously failed before any steps due runner allocation errors (`runner_id=0`, no runner name/logs). Flutter tests and Web/Windows builds remain unverified.
- Vercel previously exposed a Dart syntax error in the landing page; the source fix is committed, but a subsequent successful build has not been verified because deployment attempts were blocked by the daily quota.
- PR #23 remains open, draft, and unmerged.
- No app production deployment, Edge Function deployment, PR merge, or production business-data change was performed.

## Deferred by Owner

- Facebook, Instagram, and TikTok account linking remains deferred. The five social migrations remain unapplied:
  - `20261211006000_phase59_social_intelligence_foundation.sql`
  - `20261211007000_phase60_social_oauth_security.sql`
  - `20261211008000_phase60_social_metric_semantics.sql`
  - `20261211009000_phase60_allow_valid_engagement_rates.sql`
  - `20261211010000_phase60_fix_provider_post_upsert_index.sql`
- Leaked Password Protection remains deferred.
- Do not configure or deploy social OAuth/sync functions until the Owner resumes that work.

## Next work sequence

1. Continue reviewing RLS policies and RPC callsites, especially the single-versus-bulk assignment target-role discrepancy.
2. Add and run focused SQL regression tests in an approved non-production database path; no such path currently exists.
3. Retry GitHub Actions after runner allocation recovers; verify Flutter tests and Web/Windows builds.
4. Re-run Vercel preview after the daily quota allows it; do not claim build success until logs confirm it.
5. Keep PR #23 unmerged and do not deploy the app or Edge Functions without separate explicit approval.


## Latest verified snapshot — 2026-12-12 16:24 UTC

- Production has **98 applied migration versions**; latest version is `20261212163056`.
- Branch SQL migration files: **103**.
- Migration `20261212162356_revoke_anon_public_function_execution.sql` removes `EXECUTE` for `anon` and inherited `PUBLIC` on 12 public-schema invoker functions. Explicit `authenticated` and `service_role` execution remains. No function bodies, table rows, or app business data were changed.
- Post-apply verification: **0** public tables without RLS; **0** public SECURITY DEFINER functions without explicit search_path; **0** anon-executable public functions; **0** duplicate permissive policy groups.
- Security Advisor still reports 13 authenticated-callable SECURITY DEFINER routines (permission/RLS helpers and guarded app RPCs) and the previously deferred Leaked Password Protection warning. Do not blanket revoke authenticated execution; finish per-function app-callsite review and isolated regression tests first.
- Performance Advisor still reports 111 informational unused-index observations. No indexes were dropped.
- This migration does not resolve the app-level test/build gap. No staging project was created; no PR merge, app deployment, or Edge Function deployment occurred.


## Completed role/permission concurrency hardening — 2026-12-12

- Applied production migration **20261212162801** and committed the matching branch file `supabase/migrations/20261212162801_serialize_permission_override_role_changes.sql`.
- Permission set and clear operations now lock the target user row while checking Owner status; role changes use the same row lock. This serializes concurrent promotion-to-Owner and permission-override operations.
- Role update explicitly rejects NULL/unsupported role values. Permission set/clear explicitly validate non-empty known permission keys; permission set rejects a NULL boolean.
- Catalog verification: all three RPCs remain SECURITY DEFINER with empty search_path; authenticated/service_role grants preserved; anon execution denied. Public table RLS audit remains clean.
- Not yet executed: authenticated end-to-end tests and a two-session concurrency test. These need a non-production database; no staging project was created.


## Active-session and import-row access fixes — 2026-12-12

- Applied migration **20261212162947** to require an active CODEX account for ownership branches in attendance, knowledge article reads, AI action-log inserts, and support-ticket read/write policies. The former `auth.uid()` ownership paths could outlive CODEX deactivation while an Auth session remained valid.
- Applied migration **20261212163056** to remove legacy role-name checks from `client_import_rows`. Read/insert/update now require active status plus `clients.import`, and rows are scoped to the creator's batch unless the user also has `clients.view_all`.
- Catalog inspection confirms the updated policies and clean global RLS/anon-function/search_path/duplicate-policy checks.
- Runtime tests with a disabled user and cross-user batch IDs are pending; they require a non-production test database. No staging project was created.


## Exact migration reconciliation check — 2026-12-12

- Compared the live production history with every branch migration filename after correcting seven legacy version-prefix mismatches.
- **98 of 98** applied production versions now have an exact local file match.
- Exactly five local-only migrations remain pending, all related to deferred Facebook/Instagram/TikTok social integration. No unrelated migration is pending.


## Internal authorization helpers isolated from public API — 2026-12-12

- Applied migration **20261212163731** and committed `supabase/migrations/20261212163731_move_internal_auth_helpers_to_private_schema.sql`.
- Moved six internal role/identity/permission helpers to `private`, updated all dependent database function bodies and RLS policies, and granted schema usage/EXECUTE only to authenticated and service_role (no anon access).
- Verified 196 RLS policies use the private helpers and no public/private function body retains an old public helper reference. The private helper smoke check with no JWT returns disabled/false/null as expected.
- Supabase Security Advisor now reports **7**, down from 13, authenticated-callable SECURITY DEFINER functions. These seven are application RPCs that the Flutter app directly invokes and which have their own authorization checks; grants were retained to preserve app workflows.
- Current catalog check: 0 public tables without RLS; 0 public anon-executable functions; 0 public SECURITY DEFINER functions without explicit search_path; 0 duplicate policy groups; 6 private helper functions with no anon execute.
- Still pending: real Owner/Admin/Member API regression tests, disabled-account test, cross-user import batch test, two-session role/permission concurrency test, and successful Web/Windows/Flutter builds. Leaked Password Protection remains Owner-deferred.


## Social database migrations completed — 2026-12-12 16:49 UTC

- Applied all five previously pending social integration database migrations. Applied versions: `20261212164737`, `20261212164744`, `20261212164749`, `20261212164750`, `20261212164751`.
- Added two database hardening migrations: `20261212164817` (explicit service-role-only RLS policies for OAuth state/token references) and `20261212164909` (covering indexes for new foreign keys).
- All local SQL migration files have been renamed/reconciled to the exact production versions. Production history and branch both contain **106** migrations; **106/106** match; no pending or unmatched migrations remain.
- New social data tables all have RLS. OAuth state and token-reference data are inaccessible to anon/authenticated; OAuth Vault read/write functions are executable only by service_role. Social analytics reads require active user + `social.view`.
- Added daily-period versus lifetime-snapshot metric semantics and corrected engagement-rate validation. Provider post upsert now has the expected unique index.
- Verified zero public tables without RLS, zero anon-executable public functions, zero public SECURITY DEFINER routines without explicit search_path, zero duplicate policy groups, and no remaining unindexed foreign keys in the latest Performance Advisor scan.
- Current social records remain unchanged: one existing Instagram social account, zero social posts, zero provider connections, zero OAuth states, and zero token references. No provider account was connected and no tokens were stored.
- Database foundation only: Meta/TikTok developer credentials, OAuth Edge Functions, scheduler and live sync are still not configured or deployed. PR #23 remains draft/unmerged; no app or Edge Function deployment.
- Remaining warnings: seven guarded application SECURITY DEFINER RPCs and the Owner-deferred Leaked Password Protection setting; 120 informational unused-index observations remain under review.


## Phase 1 — production database final audit (2026-12-12, live read-only checks)

This section supersedes older snapshot counts and pending-migration statements above.

- Live project: `ACTIVE_HEALTHY`, PostgreSQL 17.12.
- Live migration history: **106 applied**, latest `20261212164909`. The live history list includes the five social migrations plus two follow-up OAuth/FK hardening migrations. Reconcile the repository file list against all 106 live versions before any next migration; older text above claiming 99/104 or five social migrations pending is stale.
- Public schema: **70 base tables**, all 70 have RLS enabled; **204 policies**; zero public tables without a policy.
- Public function surface: **43 functions**; zero anon-executable SECURITY DEFINER functions; zero public SECURITY DEFINER functions missing an explicit search_path; **7** authenticated-callable SECURITY DEFINER RPCs remain and are listed by Security Advisor. Do not revoke or rewrite them without callsite review.
- Constraints/indexes: **126 foreign keys**, all 126 verified to have a valid supporting leading-column index; zero invalid indexes; zero unvalidated public constraints.
- Triggers: **63 non-internal public triggers**, all enabled.
- Public views/materialized views: zero.
- Storage: four private buckets (`codex-private`, `codex-task-files`, `owner-weekly-reports`, `codex-chat-files`) and 12 storage policies. Policy expressions were inspected; no public bucket found.
- Scheduled jobs: three active pg_cron jobs. Latest recorded run for each was successful: weekly owner report (Dec 10), infrastructure checks (Dec 12), invoice overdue status (Dec 12). Infrastructure check job has repeated successful five-minute runs.
- Extensions installed: seven (`pg_cron`, `pg_net`, `pg_stat_statements`, `pgcrypto`, `plpgsql`, `supabase_vault`, `uuid-ossp`).
- Account mapping: three CODEX app profiles and five Auth users. Two confirmed Auth users have no corresponding `app_users` profile; both are confirmed, non-anonymous, non-SSO accounts. This is an investigation item only: no account was deleted or changed.
- Health Advisor: no health issues. Security Advisor: seven guarded authenticated-callable SECURITY DEFINER RPCs plus Owner-deferred Leaked Password Protection. No RLS-disabled public tables or anon-executable definer functions found.
- Index review: seven groups of same/overlapping index keys identified across assignments, weekly report files, attendance, automation runs, and social metrics. These are review candidates, not proven waste; no indexes were dropped. Advisor's unused-index observations are informational and are not sufficient alone to drop indexes.
- No schema or business data was changed during this audit. All checks in this section were read-only.

### Phase 1 findings / next checks

1. Investigate the two Auth users without CODEX profiles and determine whether they are intentionally provisioned, abandoned, or pending setup. Do not delete them without Owner confirmation.
2. Review the seven authenticated RPCs and run authenticated Owner/Admin/Member regression tests in a disposable database path. Production must not be used for impersonation or destructive tests.
3. Review the seven overlapping-index groups using full definitions and workload evidence before considering any DROP.
4. Confirm repository migration files exactly match all 106 applied versions; the old migration reconciliation paragraphs above are stale and must not be used as rollout instructions.
5. Keep Leaked Password Protection deferred as previously requested.
6. Social schema is now applied; social provider OAuth credentials/connections and sync execution remain separate, unconfigured work.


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


## Phase 2 — Supabase Edge Functions security and operations audit (2026-12-12)

### Live inventory

All seven deployed Edge Functions are ACTIVE. Versions and platform JWT verification:

| Function | Version | `verify_jwt` | Handler-level authorization |
|---|---:|---:|---|
| `generate-owner-weekly-pdf` | 5 | false | Validates Owner session and active Owner profile, or validates a cron-secret hash |
| `check-infrastructure` | 8 | false | Validates `infrastructure.manage` permission, or validates a database-stored cron secret |
| `codex-username-login` | 4 | false | Public username/password login; calls Supabase Auth password sign-in |
| `codex-create-user` | 3 | true | Validates caller JWT and active Owner role |
| `codex-ai-assistant` | 7 | true | Validates caller JWT and `ai.view` permission |
| `codex-automation-engine` | 3 | true | Retired endpoint; returns HTTP 410 and directs clients to database triggers |
| `test-api-integration` | 5 | true | Validates caller JWT and `integrations.manage` permission |

The three functions with platform JWT verification disabled are not automatically public in the authorization sense: the PDF and infrastructure functions perform explicit server-side checks; the username-login function is the intentional unauthenticated credential-exchange endpoint. No function was invoked with production credentials during this audit.

### Confirmed safeguards

- `codex-create-user` authenticates the caller with `auth.getUser()`, checks an active Owner profile, limits created roles to Admin/Member, and records an audit event.
- `codex-ai-assistant` validates the user JWT and `ai.view` permission before reading business context; its system prompt restricts proposed actions and it logs proposals for approval rather than executing them directly.
- `test-api-integration` requires a valid user JWT and `integrations.manage`, stores integration secrets through dedicated Vault RPCs, limits redirect handling to same-origin, and blocks obvious private/reserved IP targets during DNS validation.
- `check-infrastructure` validates the scheduled-run secret through a database RPC and checks `infrastructure.manage` for manual runs.
- `generate-owner-weekly-pdf` validates an active Owner when called manually; its scheduled path uses a SHA-256 verifier and a server-side Supabase key.
- `codex-automation-engine` is retired and returns 410; no code path in this function performs automation work.

### Findings requiring remediation or a product decision

1. **Username login has no application-level abuse throttle in the function.** The endpoint is intentionally `verify_jwt=false`, resolves a username to the linked Auth email with a privileged server client, then calls `signInWithPassword`. The handler has no per-IP/per-username throttling, progressive delay, or CAPTCHA/risk control. Supabase Auth has its own rate controls, but this custom username-resolution endpoint should have an explicit abuse-control design and tested limits. Do not turn on `verify_jwt` for this endpoint: it must accept unauthenticated login attempts.
2. **Potential DNS-rebinding SSRF in outbound URL checks.** `check-infrastructure` and `test-api-integration` resolve a hostname and reject private/reserved answers, but subsequently call `fetch()` using the hostname, which performs a separate DNS resolution. A hostile domain whose answers change between validation and connection could bypass the earlier IP check. This is particularly sensitive in `test-api-integration`, which may attach a stored bearer/API-key/basic credential to the outbound request. The durable fix should use an egress mechanism that pins the validated destination IP while preserving TLS hostname verification, or restrict destinations to a trusted provider/domain allowlist. Do not rely on the current preflight DNS lookup alone as a complete SSRF defense.
3. **Weekly PDF Arabic text is lost.** The PDF helper deliberately strips all non-ASCII characters before rendering. Arabic employee names therefore become the fallback label (for example, an employee UID), not the actual display name. This is a confirmed output defect for an Arabic CODEX workspace; it needs a Unicode font and correct RTL shaping/layout before the report is considered bilingual.
4. **Weekly PDF regeneration is not failure-atomic.** The function deletes existing `weekly_owner_report_files` rows before generating and uploading all replacement PDFs. A later upload/insert failure can leave the report without its previous file metadata, even though the prior report may have been usable. Prefer generate-to-temporary-path, validate all uploads, then atomically swap metadata and clean old objects after commit.
5. **Cron timeout mismatch is a reliability risk, not a confirmed outage.** The infrastructure cron invokes the function with a 15-second HTTP timeout. The handler processes monitors sequentially (up to 20) and each DNS/HTTP check may consume multiple seconds. Under a larger monitor set this can exceed the cron caller timeout. Current cron history showed successful recent runs, so this is a capacity risk rather than an observed failure.
6. **Cron verifier lifecycle.** `generate-owner-weekly-pdf` embeds a SHA-256 verifier constant in its deployed source. The secret itself is not present in source, but rotating the verifier requires coordinated function-code deployment. Prefer the same database/Vault-backed verification pattern used by infrastructure checks, with separate per-function secrets.

### Logs and cron evidence

- Queried the last 24-hour log window (2026-12-11 17:00 UTC through 2026-12-12 17:00 UTC): 944 `edge_logs`, 562 `function_logs`, and 286 `function_edge_logs` records, among other sources.
- A focused text search for error/exception terms in those function log sources returned no matching rows. This is a narrow query, not proof that no failures occurred.
- The three active database cron jobs remain: weekly owner report, infrastructure checks every five minutes, and daily overdue-invoice status.
- No Edge Function was invoked, modified, redeployed, or disabled. No secrets were read or changed. No production business data was modified.

### Phase 2 decision

- Prioritize explicit abuse controls for username login, DNS-rebinding-resistant outbound networking for integration checks, Arabic/RTL PDF rendering, and failure-atomic report regeneration.
- Preserve `verify_jwt=false` for the three functions whose request model requires custom/manual authentication, while keeping their handler-level checks.
- Keep the retired automation endpoint disabled by its 410 response until all callers are confirmed migrated.
- Source fixes may be prepared on the branch, but deployment to production requires separate approval. Existing Edge Function versions remain unchanged.


### Deployed source parity and social-function source review — follow-up (2026-12-12)

#### Deployed Edge Function source parity — reconciled

- Compared the exact deployed `index.ts` contents against the branch files for all seven active production functions.
- Five functions were exact matches on first comparison.
- `codex-create-user` had only a CORS allowlist/implementation drift (two additional allowed Vercel origins in the deployed source).
- `codex-automation-engine` had only a retired-endpoint response-text drift.
- Updated the two branch files to the exact deployed source contents; re-fetched all seven pairs and verified **7/7 exact content matches**.
- This is a Git branch source synchronization only. No production Edge Function was deployed or modified.

#### Social Edge Functions — source reviewed, not deployed

The branch contains four social functions, but the live production inventory contains none of them. Their source is therefore reviewed as pre-deployment code only; they are not live endpoints.

- `social-oauth-start`: validates a user JWT and `social.manage`, loads the selected account through the caller's RLS context, creates a 256-bit random state, stores only its SHA-256 hash with a 10-minute expiry, and uses PKCE for TikTok.
- `social-oauth-callback`: intentionally public browser redirect; atomically consumes a non-expired, unused state row, exchanges provider codes server-side, checks the selected provider/account match, and stores token material through `store_social_provider_token` rather than returning tokens to the browser.
- `social-sync`: validates user JWT plus `social.manage` for user calls; accepts service-role calls only through the service credential; checks the selected social account and connected provider record; retrieves tokens through the server-side Vault RPC; sanitizes provider error messages; and records sync-run status.
- `social-sync-scheduler`: requires an exact service-role bearer credential, then calls `social-sync` for connected accounts. It is not configured as an active production cron job.
- `supabase/config.toml` sets `verify_jwt=false` only for the OAuth callback, as expected for the external provider browser redirect. Other social functions use the default JWT verification setting.
- No Meta/TikTok credentials, OAuth secrets, account connections, social sync schedules, or publishing features were activated by this review.

#### Social pre-deployment checks still required

1. Test OAuth state replay, expiry, wrong-provider callback, mismatched account, and callback failure/retry behavior against provider sandbox/test apps.
2. Verify Vault RPC execute grants and that a user with `social.manage` cannot retrieve another account's tokens by changing `social_account_id`.
3. Add bounded scheduler batches/continuation or a queue before enabling recurring sync at scale; the current scheduler processes every connected account sequentially.
4. Confirm provider API scopes, token refresh and revocation behavior with current Meta/TikTok app review requirements before enabling live credentials.
5. Keep the callback URL and provider redirect URI identical to the registered provider configuration.

No social function was deployed, invoked, or enabled; no OAuth secrets or tokens were accessed.


## Phase 3 — Remediation implementation (2026-12-12, in progress)

### Completed in branch: failure-atomic weekly PDF replacement

Confirmed defect: the deployed weekly PDF generator deleted all existing `weekly_owner_report_files` rows before creating and uploading replacement PDFs. A later upload or insert failure could leave the report without its previous file metadata.

Branch-only remediation prepared:

- Added migration `20261212190000_atomic_weekly_owner_report_pdf_swap.sql`.
- Added `public.replace_weekly_owner_report_files(uuid,jsonb,text)`, a transaction-scoped metadata swap restricted to `service_role`, with an empty search path, bounded payload size, exactly one aggregate PDF, validated report-specific run paths, duplicate checks, and a row lock on the report.
- Updated `generate-owner-weekly-pdf` to upload every file to a new immutable `/runs/{uuid}/` path first, then call the atomic database function. The previous metadata remains intact until the replacement transaction commits.
- If generation or upload fails before the swap, the function attempts to remove only the newly uploaded objects. After a successful swap, it removes old storage objects as best-effort cleanup; a cleanup failure does not invalidate the newly generated report.
- The previous direct delete-before-generation and separate metadata insert/update sequence has been removed.

### Validation performed

- Static source assertions passed for: service-role-only grant, report row lock, single aggregate requirement, bounded JSON payload, new immutable run paths, no pre-generation metadata deletion, RPC invocation after uploads, rollback cleanup, and non-fatal old-object cleanup.
- Reviewed the live table columns and unique indexes to match the RPC insert shape.
- No Deno executable, PostgreSQL client, or Flutter/Dart SDK is available in the current execution environment. Therefore **the Edge Function has not been type-checked or executed, and the SQL migration has not been parsed/applied against a database**. Static checks are not a substitute for those tests.
- Migration is present on the branch only. Production migration ledger remains unchanged; no Edge Function was deployed and no report rows or storage objects were modified.

### Remaining Phase 3 work

1. Arabic PDF: Noto Naskh Arabic regular/bold font assets already exist in the repository, but correct output also requires Arabic shaping and bidirectional layout. Font embedding alone is not sufficient; implement and visually verify the full RTL pipeline before marking complete.
2. Username login: add an explicit abuse-control strategy with atomic, bounded counters and expiry, without breaking unauthenticated credential exchange or disclosing whether usernames exist.
3. SSRF: replace DNS-preflight-then-fetch with destination-pinned egress or a trusted provider/domain allowlist. Do not label the current preflight DNS validation as a complete fix.
4. Infrastructure cron: benchmark the worst-case monitor batch and introduce bounded batches/continuation or a queue before monitor volume grows.
5. Run Deno type-check/tests, apply the migration to an isolated database or approved test transaction, and verify generated PDFs visually before any deployment approval.
