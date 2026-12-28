# CODEX Stage 3 — Functionality & Integrations Closeout

**Assessment date:** 2026-12-28  
**Branch:** `codex/unified-mainline-phase1-2026-12-27`  
**Assessment:** **NOT CLOSED — implementation review progressed; production and runtime acceptance gates remain open.**

## Completed on the active branch

- Finance invoice reversal client uses the request-key RPC contract and preserves retry idempotency.
- Sales, quotations, contracts, invoices, CRM, notifications, clients, projects, tasks, reports, AI panel, and social UI received source-level review and targeted lifecycle safeguards.
- Social Edge Function source was previously compared against the active branch for five deployed functions; the comparison was exact at that review point.
- Project/quotation invoice linkage, sales-own quotation insertion, and project payment reversal schema/RPC changes are present as branch migrations.
- README records the branch-only changes and their scope.

## Production gates still open

The following five migrations are present on the branch but absent from the current Supabase migration history:

1. `20261228002000_link_quote_invoices_to_contract_projects.sql`
2. `20261228003000_allow_sales_create_own_quotation_insert.sql`
3. `20261228004000_project_payment_reversals.sql`
4. `20261228005000_lock_api_integration_secret_and_endpoint_writes.sql`
5. `20261228006000_preserve_weekly_owner_report_pdf_versions.sql`

The deployed Production reversal RPC/schema still follows the older contract, while the branch application expects the request-key contract. The API-integration ACL hardening and weekly-PDF version-retention changes are also branch-only. These changes require coordinated, explicitly approved rollout steps; do not apply or deploy them without separate explicit approval.

## Runtime / integration gates still open

- **AI provider:** Production Edge Functions are active, but provider secrets cannot be read. The last recorded Agent run failed because no confirmed free provider was configured. A successful authenticated, user-authorized run with a confirmed free provider has not been demonstrated.
- **AI Agent tools:** No tool execution or commercial mutation was run in this review. Runtime invocation needs a real authenticated user session; do not bypass it with service-role SQL or synthetic runs.
- **OAuth/social:** The last verified Production snapshot had three social account rows but zero provider OAuth connections. OAuth must be configured and tested against an authorized real account.
- **External API integrations:** The last verified Production snapshot had no configured API integration records. No external endpoint was called during this review.
- **Weekly PDF:** The `generate-owner-weekly-pdf` Edge Function is ACTIVE (version 14 in the current function listing), but no end-to-end PDF generation/download was triggered or claimed successful.
- **Security:** The earlier Supabase Advisor review identified 40 SECURITY DEFINER execution warnings; not all 40 were manually audited. This remains a review item, not a blanket assertion of exploitable vulnerabilities.

## Verification boundaries

- Branch source and selected lifecycle guards were re-fetched after commits and checked textually.
- No Dart analyzer, tests, Flutter build, APK, device install, or runtime acceptance tests were run; these remain assigned to Stage 5 per project instructions.
- No Production database writes, migration applications, Edge Function deployments, Secrets changes, Cron changes, Vercel builds/deployments, GitHub PRs, merges, or pushes were performed in this closeout.
- No backup or business data was deleted.

## Closure decision

Stage 3 **must remain open** until all five migrations are separately approved and applied in a coordinated rollout, the AI Agent has a confirmed free provider and an authenticated successful run, and the required OAuth/API integrations receive authorized end-to-end verification. Source-level changes alone do not satisfy those acceptance criteria.


## Additional verification — 2026-12-28

- Re-fetched all eight relevant deployed Edge Function entrypoints from Supabase Production and compared their full source text with the active branch:
  - `codex-ai-assistant` v19 — exact match.
  - `codex-ai-agent-runtime` v15 — exact match.
  - `codex-ai-automation-worker` v3 — exact match.
  - `social-oauth-start` v8 — exact match.
  - `social-oauth-callback` v8 — exact match.
  - `social-sync` v9 — exact match.
  - `social-sync-scheduler` v9 — exact match.
  - `test-api-integration` v13 — exact match.
- Rechecked Production schema using read-only SQL: the legacy payment-reversal RPC exists; the request-key RPC does not; `client_payment_reversals.project_id` and `request_key` columns do not exist.
- Rechecked Supabase migration history: the three original Stage 3 migrations (020/030/040) remain unapplied.
- GitHub commit status for the reviewed branch commit reports three Vercel checks in failure state, each linking to a Vercel build-rate-limit / upgrade notice. This is a blocked check, not evidence of a source compilation error. No build or deployment was triggered during this review.
- A Supabase log query attempt could not be completed because the log-query backend rejected the schema/query. No conclusions about recent runtime error rates are drawn from logs.
- This verification is read-only and does not change the Stage 3 closure decision.


## Security review progress — 2026-12-28

A fresh Supabase Security Advisor snapshot still reports 40 authenticated-callable SECURITY DEFINER functions and one leaked-password-protection warning. The 40-function catalog check confirmed:
- All 40 set an empty function search_path.
- EXECUTE is blocked for `anon` on all 40.
- EXECUTE remains available to `authenticated`, which is why the Advisor continues to flag them.
- The three `private` tables flagged for RLS-without-policy have RLS enabled; neither `anon` nor `authenticated` has direct SELECT on them. The `private` schema itself is not usable by `anon`. These findings do not by themselves establish a data exposure.

A targeted manual source review of high-impact RPCs confirmed explicit role/permission and state checks in the inspected definitions:
- User deletion is a soft delete, Owner-only, rejects self-deletion and protects Owner accounts.
- User activation/role/permission changes are Owner-only, protect self/Owner targets, and write audit records.
- Client assignment RPCs require `clients.assign` and enforce client visibility/assignment scope.
- Invoice payment recording requires `finance.view` and `finance.manage`, validates amounts and methods, locks the invoice, and enforces request-key idempotency.
- Legacy AI action execution requires `ai.view` and `ai.manage`, a recorded approval, a reviewer distinct from the executor, and task-management permission for task creation.
- AI Agent task creation checks the authenticated actor, run ownership/management, running state, finalized plan, exact proposed input, enabled tool, approval from a different user when required, and retry idempotency.

This is a targeted review, not a completed line-by-line audit of all 40 functions. The leaked-password-protection warning remains open. No advisor remediation, grants, auth settings, or Production data were changed.


Additional RPC spot-checks:
- Attendance review requires the review/manage permission and rejects the period submitter as reviewer.
- AI legacy-action review requires both AI view/manage permissions and rejects the original requester.
- AI Agent run review requires `ai.manage`, a finalized plan, a pending approval record, and a reviewer distinct from the requester.
- Knowledge-article approval/rejection requires `knowledge.manage`, a pending-review state, and a reviewer distinct from the submitter.
- Attendance schedule generation requires attendance management, validates the assignment date range, locks the assignment and active shift, and rejects conflicting snapshots from another assignment.
- Client Excel import requires `clients.import`, caps the payload at 10,000 rows, serializes imports, and replays an existing batch idempotently.
- Client export audit RPC validates export type and the corresponding export/view/import/report permission.
- Employee directory reads require an active CODEX account and limit the result to self unless a team/attendance/report directory permission is present.

These additional checks improve confidence in the inspected RPC subset but do not replace the remaining function-by-function review or resolve the leaked-password-protection Advisor warning.


## API integration credential hardening — 2026-12-28

A focused Production ACL review found that the authenticated role had table-wide INSERT and UPDATE privileges on `public.api_integrations`. Because the same role could write both `secret_reference` and `public_config`, a user with integration-management permission could potentially repoint a stored credential or redirect its configured destination before invoking the server-side checker. The Vault RPCs themselves were restricted to `service_role`, but the table ACL did not preserve that boundary.

Branch-only remediation added:
- `20261228005000_lock_api_integration_secret_and_endpoint_writes.sql`: revoke table-wide INSERT/UPDATE from `public`, `anon`, and `authenticated`; grant authenticated INSERT only on the fields required to create a new integration plus `secret_reference` solely for backward compatibility with deployed clients that send `NULL`; a trigger rejects every non-NULL client-supplied Vault reference. UPDATE is limited to `connection_status`, `last_error`, and `updated_at`, excluding both `secret_reference` and `public_config`.
- The integrations UI no longer submits `secret_reference: null`; the server-side Vault RPC remains the only path that sets the reference.
- `supabase/tests/api_integration_secret_reference_privileges_regression.sql` asserts that authenticated cannot insert/update the Vault reference, cannot update endpoint configuration, and retains only the expected UI write columns.

Production was inspected read-only and **was not changed**. The new migration is not applied to Production. The regression SQL was added but not executed, in accordance with the Stage 5 test gate. Stage 3 remains **NOT CLOSED** until the coordinated application/database rollout and remaining runtime acceptance gates are completed.


## Backup-retention hardening — 2026-12-28

A source review found that the weekly PDF regeneration path removed previous Storage objects and replaced the only active file metadata rows. This conflicted with the project requirement to retain backups and previous versions. The currently deployed `generate-owner-weekly-pdf` Production function (ACTIVE v14) was re-fetched and still contains the old-object removal path; Production has not been changed.

Branch-only remediation:
- `20261228006000_preserve_weekly_owner_report_pdf_versions.sql` adds an Owner-readable, non-client-mutable history table for prior report-file metadata. The archive references parent reports with `ON DELETE RESTRICT`, so archived report versions prevent parent-report deletion.
- The replacement RPC archives existing file metadata before replacing the current file rows.
- `generate-owner-weekly-pdf` no longer removes previous PDF objects during successful regeneration. Its failure cleanup still removes only partial objects uploaded by the failed in-progress run, not prior generated report versions.
- The Owner reports UI now displays prior archived versions and allows downloading them.
- `supabase/tests/weekly_owner_report_version_retention_regression.sql` checks archive permissions and archive-before-replace ordering. It has not been executed; tests remain deferred to Stage 5.

The migration and Edge Function changes are branch-only and have not been applied/deployed to Production. Existing Production PDF files were not deleted or modified during this review. Stage 3 remains **NOT CLOSED** pending coordinated, separately approved rollout and the remaining runtime acceptance gates.


## Consolidated Stage 3 status — 2026-12-28 (follow-up)

- Re-read the active-branch closeout after the API-integration and backup-retention remediations. The Production gate now contains **five** pending migrations, not three: 020, 030, 040, 050, and 060. Earlier references to only three migrations describe the original sales/finance rollout and are superseded by this consolidated list.
- A fresh read-only Supabase migration-history query confirms the latest applied migration remains `20261227224604_codex_ai_agent_global_department_guard`; none of the five migrations above is recorded as applied.
- A fresh Security Advisor read still reports 40 authenticated-callable SECURITY DEFINER warnings and the leaked-password-protection warning. This is an inventory signal, not proof that every function is exploitable. No blanket revocation is safe without checking each function's intended caller and internal dependencies.
- The branch-only fixes for API-integration secret/endpoint writes and weekly PDF version retention remain unapplied/undeployed in Production. No Production write, deployment, secret update, Cron change, Vercel build, test, analyzer, Flutter build, or APK operation was performed in this follow-up.
- Vercel build-rate-limit failures remain an external release blocker for the required coordinated app/database rollout. Do not work around them by initiating builds or deployments without explicit approval.
- Stage 3 remains **NOT CLOSED**. The next safe implementation work is source-level review and documentation on the active branch; Production migration 05000, migration 06000, and the related Edge Function deployment each require their own explicit approval.
