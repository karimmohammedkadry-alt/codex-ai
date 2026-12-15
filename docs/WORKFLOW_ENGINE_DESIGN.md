# CODEX — Generic Approval & Workflow Engine Design

**Status:** Architecture proposal only — no schema migration or runtime implementation  
**Branch:** `audit/migration-reconciliation-2026-12-15`  
**Scope:** Reusable approvals for CODEX business modules; Social and Leave Management are excluded.

## 1. Existing behavior and the problem

The current system has separate approval lifecycles rather than a reusable workflow engine:

- `ai_action_logs` stores AI action proposals and review/execution metadata. Its review and execution are protected by dedicated server-side RPCs.
- `employee_target_updates` stores pending/approved/rejected employee progress submissions, reviewer identity, review timestamp and review note. Approved progress is synchronized to the target's actual value.

These are valid feature-specific flows. They should not be replaced abruptly, and their current permission checks and audit behavior must remain intact during any migration.

The missing capability is a centrally configured process that can route a typed business request through one or more approval steps, assign reviewers, record decisions, and provide a unified queue/history.

## 2. Design principles

1. **One workflow engine, not one approval table per feature.** Feature modules submit typed requests through a shared service.
2. **Definitions are versioned and immutable once used.** Editing a workflow creates a new version; in-flight requests retain their original version.
3. **Business records remain owned by their modules.** The engine stores a typed reference and decision history; it does not copy invoices, expenses, budgets, targets or AI payloads into a generic JSON blob as the source of truth.
4. **No client-authoritative decisions.** Submission, approval, rejection, cancellation, delegation and execution are validated server-side.
5. **RLS and permission checks are both required.** UI visibility is not authorization.
6. **Idempotent transitions.** Repeated taps, retries or duplicate network delivery must not approve or execute the same step twice.
7. **Auditability over destructive edits.** Decisions are append-only events; corrections use explicit reversal/reopen events with actor and reason.
8. **Arabic/English and RTL/LTR are presentation concerns.** Persist stable status/action keys, not translated labels.

## 3. Proposed conceptual data model

Names below are logical names, not approved SQL identifiers. Exact tenant/account columns and naming conventions must be aligned with the current database before any migration is authored.

### A. Workflow definitions

**workflow_definitions**
- Stable workflow key, display name, description, module/business type.
- Active/inactive state.
- Created/updated actor and timestamps.

**workflow_definition_versions**
- Definition reference and monotonically increasing version number.
- Immutable JSON/configuration snapshot after first use.
- Activation timestamp and author.
- Unique constraint on definition + version.

**workflow_steps**
- Belongs to one definition version; ordered step number.
- Approval mode: any-one reviewer or all assigned reviewers.
- Reviewer resolution rule: named user, role/permission, manager, or configured group.
- Optional SLA duration and escalation target.
- Whether a step may be skipped, and under which explicit condition.
- No arbitrary executable SQL or client-provided function names.

A definition version must be validated before activation: at least one step, valid reviewer rule, no duplicate step numbers, supported transitions only, and no impossible reviewer resolution.

### B. Workflow requests

**workflow_requests**
- UUID, definition-version reference, stable request type.
- Typed business reference: entity type + entity UUID/key.
- Requester identity and submission timestamp.
- Current status, current step number, and optimistic-lock version.
- Minimal immutable display snapshot for the queue (title, amount/currency or summary where appropriate); source module remains authoritative.
- Optional cancellation/withdrawal metadata.

A polymorphic business reference cannot have a normal FK to every module table. Therefore:
- Restrict allowed entity types to a server-maintained allowlist.
- Validate the referenced row in the module adapter at submission and before final execution.
- Re-check caller permission and object visibility on every transition.
- Never construct dynamic SQL table names from untrusted client input.

**workflow_step_assignments**
- Request + step + reviewer identity or resolved reviewer group.
- Assignment status and timestamps.
- Unique active assignment per request/step/reviewer.
- Reviewer resolution must exclude disabled users and must not grant access merely because a user was assigned.

### C. Decisions and history

**workflow_events**
- Append-only event ID, request ID, step ID, actor UID, event key, timestamp.
- Decision (approved/rejected/returned/cancelled/delegated/escalated/reopened).
- Required reason for rejection, return, cancellation and override.
- Safe metadata snapshot (no secrets or unrestricted business payloads).
- Correlation/idempotency key for client retries.

**workflow_execution_records**
- Request ID, adapter key, execution status, attempt count, started/completed timestamps.
- Idempotency key, safe result reference and sanitized error.
- Unique constraint preventing duplicate successful execution for the same request/action.

Do not store credentials, payment-card data, full private documents or arbitrary unbounded JSON in workflow history.

## 4. Lifecycle

Proposed request states:

- `draft` — requester has not submitted.
- `pending` — waiting for the current approval step.
- `approved` — all required steps approved; waiting for adapter execution if applicable.
- `executing` — trusted adapter is applying the approved change.
- `completed` — adapter succeeded or approval-only request finished.
- `rejected` — a reviewer rejected the request.
- `returned` — returned to requester for correction; resubmission creates a new event and restarts the configured path.
- `cancelled` — withdrawn before an irreversible execution.
- `failed` — execution failed; retry is allowed only through a permission-checked idempotent action.

Transitions must be explicit and validated against the current row under a database lock. A stale client must not overwrite a newer decision. Rejection/return notes should be mandatory. An approved request must not be edited in place; material changes require a new request or a controlled revision.

## 5. Server-side API and security boundaries

Use narrow RPCs (or trusted server functions) for:
- Create/submit request.
- Resolve and assign current step.
- Approve/reject/return.
- Cancel/withdraw.
- Delegate/escalate where enabled.
- Execute an approved request through a registered module adapter.
- Retry a failed execution.

Each privileged RPC should:
- Use the established active-account identity and permission helpers.
- Have an explicitly reviewed execution context and a fixed empty `search_path` if SECURITY DEFINER is required.
- Fully qualify object names.
- Validate the request's current state, step, reviewer assignment and business-object permission.
- Lock the request row while transitioning.
- Write the event and state update atomically.
- Restrict EXECUTE grants to the intended authenticated role; revoke PUBLIC/anon as appropriate.
- Avoid generic client-supplied SQL, table names, RPC names or executable payloads.

Proposed permission keys (to be registered only after the permission catalog is checked):
- `workflow.view` — view requests the user is authorized to see.
- `workflow.manage` — configure definitions and versions.
- `workflow.approve` — decide assigned requests.
- `workflow.execute` — invoke an approved adapter or retry a failed execution.
- Optional module-specific permissions remain mandatory; workflow permission alone must not bypass invoice/finance/target/AI permissions.

RLS should scope requests and history to authorized requesters, assigned reviewers and users with the relevant view/manage permission. Do not expose all workflow payloads to every authenticated user.

## 6. Module adapters and safe migration path

Start with approval-only workflows that do not mutate sensitive business data. Then add adapters one module at a time.

Potential adapters after separate approval:
- Employee target progress review: preserve the current `employee_target_updates` submission and aggregation semantics.
- AI action review: preserve the current `review_codex_ai_action` and `execute_codex_ai_actions` security model; do not bypass their server-side validation.
- Project budget revisions and overhead allocations: only after the finance data model and approval roles are agreed.
- Invoice cancellation/refund or other financial actions: only after explicit reversal/refund semantics exist.

For each adapter, define:
- Supported request type and immutable payload schema.
- Source row ownership and permission requirements.
- Validation at submission and execution time.
- Idempotent execution behavior and rollback/compensation strategy.
- Audit mapping to existing module records.

Do not migrate existing approval records into the generic engine until a reconciliation proves that requester, reviewer, status, timestamps, notes and execution outcomes can all be preserved. Keep existing flows operational during a staged dual-read period; do not create two independent sources of truth for new decisions.

## 7. Queue and user experience

- Central inbox: assigned to me, submitted by me, awaiting execution, completed, rejected/returned.
- Filters: module, status, requester, reviewer, date range.
- Detail page shows source record, current step, decision history and allowed actions.
- Requesters see clear return/rejection reasons and resubmission state.
- Managers can configure workflows only with manage permission.
- Show translated labels in the UI while persisting stable keys.
- Provide loading, retry and conflict states; disable duplicate action taps while a request is in flight.
- Employee workspace can surface assigned approvals without duplicating identity or permissions.

## 8. Required tests before production

- Owner/Admin/Member and individual permission overrides.
- Active, disabled and unmapped users.
- Requester cannot approve own request unless an explicitly configured and audited exception exists.
- Unassigned reviewer cannot decide a request.
- Reviewer disabled after assignment cannot decide.
- Any-one vs all-reviewer semantics.
- Out-of-order and concurrent decisions.
- Duplicate submit/approve/execute requests and idempotency.
- Stale version / optimistic-lock conflict.
- Rejection/return requires a reason.
- Definition edits do not mutate in-flight request behavior.
- Business object deleted, archived, changed or no longer visible before execution.
- Cross-account and cross-module reference tampering.
- Adapter failure, retry, compensation and audit integrity.
- RLS tests for Owner/Admin/Member and disabled/unmapped identities.

Tests must run against a disposable/non-Production database. Static review alone is not runtime certification.

## 9. Rollout sequence

1. Inventory the current permission catalog, account scoping, audit triggers, notifications and feature-specific approval behavior.
2. Finalize request types, reviewer resolution, self-approval policy, delegation, SLA and cancellation semantics.
3. Implement definition/version and request/event schema in a disposable database.
4. Add RLS, narrow RPCs, audit and regression tests.
5. Ship read-only inbox and approval-only request type first.
6. Add one module adapter at a time.
7. Reconcile and migrate legacy approvals only after parity tests.
8. Enable workflows per module behind explicit feature permissions.
9. Run Owner/Admin/Member and disabled-user behavior tests before any Production migration.

## 10. Decisions still required

- Can requesters ever approve their own requests?
- Are reviewers resolved by fixed users, role, permission, reporting manager, or a mix?
- Is delegation allowed, and who can delegate?
- Should a step require any-one approval or unanimous approval?
- What happens when a reviewer becomes inactive or leaves the company?
- Are SLA/escalation notifications required in the first release?
- Can a requester withdraw after submission, and until which stage?
- Which first module should use the generic engine: employee targets, AI actions, or a new low-risk approval-only request?
- Which business actions require a second-person approval versus a permission check only?

## 11. Safety status

This document is a proposal only. No database migration, live data change, permission change, application workflow, notification, Production deployment or Social change was made.
