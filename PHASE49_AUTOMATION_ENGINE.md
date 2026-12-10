# Phase 49 — Automation Engine

## Architecture
The CODEX database already had an event-driven automation processor and triggers. Phase 49 consolidates on that implementation rather than maintaining a second queue/worker.

## Supported events
- clients.created
- projects.created
- tasks.created
- tasks.completed
- payments.received (including a payment inserted as paid or changed to paid)
- contracts.activated

## Supported actions
- notify_owner: creates internal CODEX notifications for active Owner accounts.
- notify_user: creates an internal notification for a configured user, assigned user, or event actor.
- create_task: creates an internal task and links it to the event's client/project where available.

## Improvements
- Automation-created tasks are marked with automation_generated and linked to their automation_run_id.
- Event payloads link notifications to the real entity type and ID.
- Rules must contain 1–5 actions.
- Unsupported action types and invalid task actions fail the run instead of being silently marked successful.
- Automation processor and trigger helper execution are revoked from direct anon/authenticated RPC calls; database triggers call the processor internally.
- Duplicate triggers added during initial inspection were removed. Existing canonical triggers remain.
- Automation page continues to manage rules and display execution history; no manual worker button is needed because processing is synchronous with the triggering database event.

## Conditions
The existing condition evaluator supports exact JSON field matching against the event payload. The rule editor currently creates empty conditions, which means unconditional rules.

## Data safety
- No sample rules, fake events, clients, tasks, payments, or contracts were inserted.
- No external messages, email, or third-party actions are sent. Notifications are internal only.
- Existing database event triggers execute only for the listed events and only when a matching rule is active.
