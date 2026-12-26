# Phase 49 — Automation Engine

## Runtime model

Automation is an enqueue-and-process workflow, not synchronous business-trigger execution.

1. A business-table trigger identifies a supported event and inserts one queued `automation_runs` row per matching active rule.
2. The queue row stores the event payload, a stable event key, the rule's action snapshot, and the rule creator UID. Later rule edits or deletion do not rewrite already queued work.
3. A `pg_cron` job invokes the private queue processor once per minute. It claims rows with `FOR UPDATE SKIP LOCKED`, so concurrent worker invocations do not claim the same run.
4. The worker executes internal database actions in a transaction separate from the business transaction that created the event. Action writes and the succeeded state commit together.
5. A failed action block rolls back its partial writes. The run is re-queued with exponential delay and a bounded attempt count; after five attempts it becomes failed.

The retired Edge Function endpoint remains unavailable (HTTP 410); the database queue worker is the configured execution path.

## Supported events

- `clients.created`
- `projects.created`
- `tasks.created`
- `tasks.completed`
- `payments.received`
- `contracts.activated`

Automation-generated tasks are excluded from `tasks.created` capture to prevent recursive task creation.

## Supported actions

- `notify_owner`: creates internal CODEX notifications for active Owner accounts.
- `notify_user`: creates an internal notification for a configured user, assigned user, or event actor.
- `create_task`: creates an internal task and links it to the event's client/project where available.

No email, WhatsApp, social-provider, or other external side effect is performed by this engine.

## Delivery and retry semantics

- A unique `(rule_id, event_key)` index prevents the same captured event from enqueueing duplicate runs for one rule.
- Creation events use the entity identity; status-transition events also include the database transaction ID so a later legitimate transition is a new event.
- Each queued run contains an immutable action snapshot and creator identity.
- A worker claims queue rows using row locks and `SKIP LOCKED`.
- Internal action writes and the run's succeeded state are atomic.
- Failures retry up to five attempts with increasing delays (1, 2, 4, 8 minutes, capped at 60 minutes); terminal failures remain visible in execution history.
- Legacy queued rows created before immutable snapshots existed are marked skipped instead of executing against potentially changed rule definitions.

## Security and operational boundaries

- The enqueue trigger and queue worker are SECURITY DEFINER functions with fixed search paths and no direct execution grants to PUBLIC, anon, or authenticated.
- Only the database scheduler invokes the worker.
- Existing RLS continues to govern user access to rules and run history.
- The UI should treat `queued` and `running` as normal asynchronous states; it must not imply that an action has completed immediately after the source record is saved.
- The current rule editor creates empty conditions (unconditional matching). The database condition evaluator supports exact JSON field matching.

## Validation status

The migration and a catalog-level SQL regression script are committed. No SQL was applied to Production, no database job was scheduled in the live project, and no tests/builds were run. The migration must be reviewed and applied through the separately approved database-change process before the asynchronous worker is active.


## Rule editor

The Flutter rule dialog supports:
- One to five ordered actions per rule, matching the database validator and worker limit.
- The three supported action types: owner notification, event-actor/assignee notification, and task creation.
- Up to ten exact-match conditions, combined with AND semantics.
- String, numeric, and boolean condition values. Conditions are matched against the event payload's JSON fields; field names are entered as the underlying payload keys (for example `source`, `status`, `amount`, or `assigned_to_uid`) and values must match the JSON type and value exactly.
- New rules are saved inactive. An Owner/authorized manager must review and activate them separately.

The editor deliberately does not expose arbitrary SQL, operators, external webhooks, email, WhatsApp, or social publishing. The `notify_user` action targets the event's assigned user when available, otherwise the event actor. The task action defaults its assignee to the event actor or rule creator.


Event payloads are intentionally allowlisted and minimal rather than full-row copies: client events retain the client ID and source; project events retain the project ID; task events retain task/project/client IDs, status, priority, assignee, and due date; payment events retain client/project IDs, amount, currency, and status; contract events retain client/project IDs and contract number. Names, contact details, message bodies, credentials, and unrelated row columns are not copied into automation history.
