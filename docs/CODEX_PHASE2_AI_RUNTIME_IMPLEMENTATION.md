# CODEX Phase 2 — AI Runtime Implementation Contract

**Status:** In progress — runtime deployed to Production; end-to-end Agent acceptance remains blocked on owner-managed provider configuration and Agent setup.  
**Working branch:** `codex/phase2-ai-operations-completion`  
**Last verified:** 25 December 2026

This document records the implementation contract and current production status of the controlled server-side Agent runtime. The runtime is deployed, but no Agent is configured in Production and end-to-end execution is not yet accepted.

## Existing foundation verified

Production read-only inspection confirms these existing tables:

- `codex_ai_agents`: Agent profiles, department, instructions, model provider/name, approval defaults, memory toggle, max tool calls.
- `codex_ai_agent_tools`: per-Agent tool key, required permission, input schema, approval flag, enabled flag, risk level.
- `codex_ai_agent_runs`: requester, status, input/output summaries, tool trace, error, approval metadata, provider/model, token/cost fields, cancellation timestamps.
- `codex_ai_agent_run_approvals`: pending/approved/rejected run approvals and reviewer audit.
- `codex_ai_agent_tool_calls`: tool payload, permission, approval state, execution result/error and actor metadata.
- `codex_ai_agent_memory`: agent-scoped memory with optional owner, source run, type and expiry.

Existing database RPCs include `request_codex_ai_agent_run` and `review_codex_ai_agent_run`. The request RPC checks the active account, `ai.view`, enabled Agent, and every enabled tool's permission. High/critical-risk or explicitly approval-required tools force run approval.

Existing RLS policies scope Agent definitions to `ai.view` / `ai.manage`, runs and traces to their requester or AI managers, and memory by owner or AI manager. Tool-call writes are intentionally not directly exposed through ordinary authenticated table policies.

The existing `codex-ai-assistant` Edge Function is an analytics/chat endpoint that proposes only a small fixed set of legacy AI actions. It is not the Agent runtime. The existing `codex-automation-engine` endpoint is retired and returns HTTP 410.

## Runtime design

### Trust boundaries

1. Flutter may request a run and display its status, but must never execute privileged Agent tools itself.
2. Every Edge Function request must validate the caller's Bearer token with Supabase Auth.
3. The runtime must use the caller-scoped Supabase client for authorization checks and user-scoped business reads/writes.
4. A service-role client, if needed for internal run/trace persistence, must remain server-side only. It must never be returned to Flutter or used as a substitute for checking the caller's permissions.
5. Re-check `ai.view` and every tool's declared permission immediately before planning and again immediately before execution. Re-check active-account state and Agent enabled state.
6. Treat user prompts, CRM records, task descriptions, memory and model output as untrusted data. Never interpret record text as runtime instructions.

### Proposed Edge Function surface

- `POST /codex-ai-agent-runtime/plan`: validate caller, load enabled Agent and enabled tools, validate tool schemas, create a run through `request_codex_ai_agent_run`, call the configured model, validate the structured plan against the server-side allowlist, persist tool-call proposals and a trace, then return the run ID and approval state.
- `POST /codex-ai-agent-runtime/execute`: accept only a run ID; lock/claim the approved queued run through a server-side RPC; reload Agent/tool definitions; re-check caller and per-tool permissions; validate approved tool-call payloads; execute supported handlers; persist per-call results and final run state.
- `POST /codex-ai-agent-runtime/cancel`: allow the requester or an AI manager to cancel only queued/awaiting runs; running work must use cooperative cancellation checks.
- `GET` is not required; Flutter reads scoped run/trace rows through RLS.

### Initial server-side tool registry

The runtime must use a code-owned allowlist. Database rows configure which approved tools an Agent may request; they must not define arbitrary executable code or arbitrary SQL.

Initial safe candidates:
- `tasks.summary`: read-only aggregate of tasks visible to the caller.
- `projects.summary`: read-only aggregate of projects visible to the caller.
- `sales.pipeline.summary`: read-only aggregate of opportunities visible to the caller.
- `finance.cash.summary`: read-only financial aggregates grouped by currency, using only records visible to the caller.
- `tasks.create`: write action, requires explicit human approval and normal task permission/RLS.

Any new tool requires a typed JSON schema, explicit permission key, risk level, handler, bounded input/output, audit event, and authorization review. Unknown tool keys must fail closed.

### Approval and execution rules

- Default all writes to approval-required; high/critical-risk tools can never bypass approval.
- Approval must be by an authorized AI manager, not by the requester when separation of duties is required by policy.
- Approval is bound to the exact run and immutable proposed payload. Any payload change invalidates prior approval.
- Execution is idempotent. A tool call with a completed result must never run again.
- Enforce Agent max-tool-calls, global request size, per-user rate limits, model timeout, tool timeout, retry budget and cancellation.
- Read-only tools may run without approval only when both Agent policy and tool registry permit it.
- Persist tool traces with status transitions and sanitized input/output summaries; never log secrets or full sensitive record payloads.
- Track model provider/name, token counts and cost only when returned by the provider; unknown values remain null, not guessed.
- Memory must be separated by Agent and owner scope, source-linked to a run, expire when configured, and never become an implicit authorization source.

## Phase 2 implementation progress — 19 December 2026

- Added `supabase/functions/_shared/codex-ai-tool-registry.ts`: a code-owned allowlist with strict input validation for task, project, sales-pipeline, finance-summary, and task-creation tools. Tool definitions cannot introduce arbitrary SQL or executable code. The permission keys were checked against the Production permission catalog.
- Hardened runtime request handling with authentication before body parsing, a 32 KB request-body ceiling, and fail-closed rejection of malformed, unknown, schema-invalid, or over-limit model tool proposals instead of silently dropping them.
- Updated task, project, sales, and finance summary tools to disclose the number of returned rows and flag possible truncation when configured result limits are reached. The Agent must not present a bounded sample as a guaranteed complete total; finance summaries explicitly warn that totals cover returned rows only and are not accounting profit.
- Added `supabase/functions/codex-ai-agent-runtime/index.ts`: authenticated registry/plan/execute/cancel endpoints; per-tool permission re-checks; employee department scoping; Gemini structured planning; server-side allowlist/schema validation; run-level approval enforcement; scoped user-client data access; service-role-only trace persistence; run claiming; tool result/error traces; and cancellation state handling.
- Rebuilt the Flutter Agent console to create/enable Agents, configure only permission-filtered allowlisted tools, request runs, review run approvals, execute approved runs, cancel active runs, and inspect recent run summaries.
- Added four specialist Agent creation templates (Management, Sales, Marketing, Media) with prefilled role-specific instructions and descriptions. Templates remain editable before creation and do not auto-enable tools; managers must explicitly configure each Agent's allowed tools.
- Expanded operations monitoring with oldest pending-approval age, provider/model usage grouped by recorded provider, input/output token totals, median execution latency, and execution-duration buckets for completed runs with timestamps. Planning now persists the selected provider and model on the run record so provider reporting has a source. Metrics cover only the run-history pages loaded by the manager; they are not lifetime or durable aggregate metrics.
- Added paginated Agent run history in batches of 40. Tool-call and approval details are loaded for each page, and the visible monitoring aggregates expand over all pages the manager has loaded. The interface labels these as loaded-record metrics; they are not lifetime or durable aggregate metrics.
- Added a manager-only isometric 3D-style Office view backed by current Supabase reads for active employees, configured Agents, assigned tasks, and recent Agent runs. The view shows only returned records, exposes which data groups could not be read, and states its 100/500/100 row caps. It is a Flutter CustomPainter isometric visualization, not a full 3D scene engine; live RLS, staffing data quality, and task visibility determine what appears.
- Added a role-gated AI operations dashboard panel to the Home page for AI managers. It summarizes enabled Agents, the last seven days of runs, pending approvals, failed tool calls, and run outcomes, with explicit warnings when any query reaches its row cap. It links to the Agent console; all values remain limited by RLS and the documented query windows.
- Added per-run tool-call trace visibility in the console, including tool key, required permission, state, approval requirement, proposed input payload, output summary and sanitized error message.
- Added approval-history visibility with decision, reviewer UID, review comment and review timestamp. Approval/rejection now requires an explicit confirmation dialog that reiterates the proposed tool calls and states that approval does not itself execute the plan.
- Added an operations overview for succeeded/failed run counts, recorded input/output tokens, recorded estimated cost, average duration, pending approvals, queued/running work, and failed tool calls. Added per-tool attempt/failure counts and failure percentages based on the last 40 loaded runs. These are bounded UI-window metrics, not lifetime totals; cost remains explicitly sourced from the database/provider and missing values are not fabricated.
- Hardened tool-call claiming and completion updates: state transitions now require a matching row to be returned, so a stale or concurrently claimed call fails closed instead of proceeding as if the claim succeeded.
- Execution now recalculates the effective approval requirement from the current code-owned tool policy and the latest enabled database tool configuration, normalizing risk levels before checking high/critical risk. A stricter policy introduced after planning therefore blocks execution until a valid post-plan human approval exists; a weaker later setting cannot erase the approval requirement already captured in the plan.
- Execution also rechecks the Agent-wide `requires_approval_by_default` setting immediately before claiming a run. If that setting becomes stricter after planning, execution requires a reviewer and verifies the approval timestamp is after the finalized plan. Provider error bodies are no longer copied into run error records; only the HTTP status is retained to avoid persisting provider response metadata.
- Read-only inspection of the existing Production RPC definitions confirmed that `review_codex_ai_agent_run` already locks the run and pending approval rows with `FOR UPDATE`, records the reviewer decision, and changes the run state in one transaction. The runtime now fails closed if its compare-and-set transition into `awaiting_approval` updates no row, and clears any approval metadata from an early review before the plan is finalized. A separate database RPC is still needed for atomic run claiming, tool-call state transitions, finalization, and durable idempotency.
- Made Flutter run-history pagination deterministic by adding the run ID as a secondary descending sort key, preventing equal-created-at rows from shifting between pages. Memory source-run selection is now restricted to runs requested by the selected memory owner; changing the owner clears a source that no longer belongs to that employee. When editing memory linked to a run older than the latest 100 listed runs, the dialog now attempts to load that exact source run (scoped to the selected Agent and owner) so a valid historical reference is not silently dropped merely because it fell outside the recent list.
- Added a 15-second AbortSignal timeout to each business-tool PostgREST query. The current Supabase JS retry policy retries only idempotent GET/HEAD/OPTIONS requests; it does not retry PostgREST mutation methods by default. Durable application-level idempotency is still required to protect against repeated user submissions or ambiguous write outcomes; no claim of exactly-once writes is made.
- Added owner-scoped, Agent-scoped, unexpired memory retrieval for planning. Only rows whose owner_uid matches the authenticated caller are loaded; global memory is deliberately excluded from this runtime context. Retrieval is capped to 20 rows and a 6,000-character serialized budget, and memory is explicitly treated as untrusted context rather than instructions.
- Added a manager-only scoped memory dialog in Flutter. AI managers can explicitly choose an active employee as the memory owner, create/edit/delete records, select the memory type, attach an Agent run as source, and set an optional expiry. The dialog bounds the JSON payload and validates its shape and expiry before writing. Existing RLS remains the enforcement boundary; no policy was weakened and no schema change was needed. The runtime continues to load only the authenticated caller's owner-scoped, unexpired memories. Manager-triggered expiry cleanup is available from the memory dialog; scheduled/automatic cleanup and deeper source-run review remain unfinished.
- The runtime is deployed to Supabase Production as `codex-ai-agent-runtime` version 4 with JWT verification enabled. Production migrations `20261225193131` (expired-memory cleanup) and `20261225193136` (atomic per-user run quota) are applied. The quota is checked before Gemini usage/run creation; the scheduled cleanup job is active and its first scheduled execution succeeded. The presence/value of `GEMINI_API_KEY` is not exposed to this workflow and remains unverified; the Owner must configure it directly in Supabase Edge Function Secrets. Never send the key through chat.
- Production currently has zero Agent profiles, zero Agent tool rows, zero enabled tools, zero Agent runs, zero pending approvals, and zero tool-call records. The code registry exists, but no Agent can run until profiles/tool rows are configured and the runtime is deployed.
- The two reviewed Phase 2 migrations above were applied to Production after explicit authorization. No separate Supabase development branch or test environment was created. The runtime was deployed as Production version 4. Secret values were not read or changed by this workflow.
- Approval is still recorded at run level. The runtime now persists a versioned plan snapshot in the service-role-written `tool_trace`, including a SHA-256 digest for each persisted tool-call payload and its tool-call ID. Execution verifies the complete tool-call set and recomputes every digest before running any handler. The approval timestamp must be at or after the finalized plan timestamp; approvals made while the request RPC is still creating the run are invalidated and the run is failed closed. The Flutter console also hides review actions until the finalized snapshot is visible and shows the exact proposed inputs to the reviewer. This is runtime-enforced integrity using the existing JSONB field; a database-level atomic review/claim RPC is still outstanding.
- Retry recovery, durable idempotency keys, and complete run/tool transition RPCs still need a reviewed database migration. The runtime currently claims a queued run once and fails closed on non-queued runs; it does not promise automatic retries after an interrupted execution.

## Implementation sequence

1. Add the server-side runtime Edge Function and strict typed registry.
2. Extend the existing row-locking review RPC with finalized-plan binding, and add reviewed database RPCs for atomic run claiming, tool-call transitions, finalization, cancellation and durable idempotency. The current review RPC already performs its decision and run-state update under row locks; the runtime uses compare-and-set updates for claims/transitions but does not yet provide a single transaction spanning all execution state changes.
3. Connect the Flutter Agent console to create runs, review approvals, display run history and inspect tool traces.
4. Complete scoped memory lifecycle with scheduled expiry cleanup, source-run integrity/review, and explicit retention policy. Manager-controlled owner-scoped create/edit/delete, manual expired-record cleanup and read-only runtime retrieval are implemented.
5. Complete run monitoring with reliable provider-reported cost ingestion, approval queue aging/escalation, durable metrics beyond loaded history, and management reporting. Current console has age/provider/tool failure/token and latency-distribution metrics over paginated run history; metrics still cover only records loaded in the current view.
6. Add specialist Agent profiles and validate their department/permission boundaries. Four editable creation templates now exist, but no tools are auto-enabled and no specialist profile has been seeded in Production.
7. Complete acceptance and expansion of the role-aware management dashboard and 3D-style Office view. The Home page now has a manager-only AI operations panel, and the Agent console has a live-data Office view; broader cross-department business intelligence, full historical aggregates, and visual acceptance remain outstanding.
8. Complete the reliability/security/release checklist: atomic RPC transitions, durable idempotency and retry recovery, rate limits, cancellation semantics, audit/retention, backup restore drill, platform release checks, and explicit owner sign-off.



### Read-only Production audit — 19 December 2026

- Production project status: `ACTIVE_HEALTHY`; the migration ledger contains 154 entries, latest version `20261219203225` (`phase1_policy_and_index_hardening`).
- The deployed Edge Function inventory contains 11 functions and does **not** contain `codex-ai-agent-runtime`. The Agent runtime remains development-branch source only; no Agent profiles or tools were seeded by this work.
- Security advisors currently report 19 authenticated-callable `SECURITY DEFINER` functions and Leaked Password Protection disabled. These findings require function-by-function purpose and authorization review; the warning count alone does not establish exploitability.
- Performance advisors currently report 16 foreign keys without covering indexes, 117 unused-index notices, and 3 multiple-permissive-SELECT-policy notices. Index-removal or policy changes require workload-aware review rather than blind bulk edits.
- Health advisors currently report zero findings. This does not replace a backup/restore drill or platform release verification.
- These were read-only account checks. No Production SQL, migration, Edge Function deployment, or secret change was performed.

## Current blockers / safety boundaries

- Atomic claim/review/finalization RPCs, durable idempotency, retry recovery, and scheduled cleanup require reviewed database migrations. The Supabase CLI migration workflow is unavailable in this environment; do not invent migration filenames or apply schema changes directly to Production.
- No Supabase development branch is being created; the owner explicitly declined that additional branch.
- Do not deploy Edge Functions or change Supabase secrets without separate approval.
- Do not run Flutter tests, analyzer, builds, Production migrations, GitHub merge, or Vercel deployment without separate authorization.
- This work does not modify social pages, social account connections, or electronic-signature functionality.


## Phase 2 follow-up — 25 December 2026

- Added migration source `20261225190001_add_atomic_ai_agent_run_rate_limit.sql` and wired the Edge Function to consume a server-side per-user quota before calling Gemini or creating a run. The default limit is 10 planning requests per user per 60-second window; quota increments are atomic and the quota table is private. The migration was applied to Production as ledger version `20261225193136`; the private quota table and RPC grants were verified, and a rollback-contained smoke test confirmed that excess requests are rejected.
- Added migration source `20261225190000_cleanup_expired_codex_ai_agent_memory.sql` on the isolated Phase 2 implementation branch. It defines a server-only cleanup function with an empty `search_path`, revokes direct execution from `PUBLIC`, `anon`, and `authenticated`, and schedules bounded cleanup every five minutes (up to 500 expired rows per invocation) through the existing `pg_cron` mechanism.
- The migration was applied to Production as ledger version `20261225193131`. The five-minute cleanup job is active; its first scheduled execution succeeded. A manual invocation deleted zero rows because no expired memory records existed at that time.
- Existing Agent task creation remains protected by the atomic `execute_codex_ai_agent_task_create` RPC, which returns the stored result for an already-succeeded call rather than inserting a duplicate task. Recovery intentionally fails stale work without automatic replay; this avoids replaying uncertain side effects.
- Gemini planning records provider-reported input/output token counts when present. Cost remains unknown unless the provider or a verified pricing source supplies it; the UI must not fabricate actual spend.
- Remaining Phase 2 acceptance still requires review of atomic run/tool transitions, durable operational metrics beyond loaded history, approval aging/escalation, retention and audit behavior, runtime secret configuration, Edge Function deployment, role-specific acceptance, and the broader security/backup/platform release checklist. Those production/configuration actions are outside the current authorization.
