# Finance and Projects — Stage 4

This document records the current source-level review and changes for invoices, finance operations, projects, tasks, and the unified calendar.

## Finance and invoices
- Invoice creation remains atomic through `create_codex_invoice`.
- Invoice payment recording remains idempotent through `record_client_invoice_payment`; the same payment payload retains its key across uncertain network outcomes.
- Payment receipts are restricted to PDF/PNG/JPG/JPEG and capped at 10 MB. Receipt metadata and Storage objects are immutable to authenticated users; if metadata linking fails after upload, the UI does not attempt a forbidden delete and directs the operator to admin cleanup.
- Payment reversal is an internal approval workflow. It does not initiate an external refund or transfer; the invoice balance changes only after the reversal is approved.
- Finance and invoice refreshes preserve the last successful snapshot, show a slim progress indicator, and queue one additional refresh when a write requests refresh while another refresh is in progress.
- Finance report export checks both finance visibility and report visibility, and records the export through the audit RPC.

## Projects and lifecycle
- Project list and project workspace refreshes preserve visible data rather than replacing the whole screen with a loading state.
- Project lifecycle (phases, task schedule, QA, bugs, deployments) also retains its last successful snapshot during refresh.
- Mutations continue to use existing permission checks and database RPCs for atomic task creation and contribution updates.
- Project dependencies and lifecycle actions remain tied to the existing task/project permissions.

## Tasks
- Task lists already use a quiet Riverpod refresh path with local upsert/removal and queued reconciliation after writes.
- Task status changes remain on the idempotent offline outbox/sync path; structured server rejections roll back optimistic state rather than being treated as offline.
- Task dependency validation remains enforced before starting/completing a new task.
- Save logic now distinguishes new tasks using both creator UID and server update timestamp, preventing imported/legacy tasks with a missing creator UID but an existing server timestamp from being inserted again during edits.

## Unified calendar
- Calendar refresh retains the current events and shows a slim progress indicator; refresh requests received during an active refresh are queued.
- Permission loading now has an explicit loading/retry state instead of briefly presenting a false “no permission” message.
- Users with task/project management permissions can access the corresponding calendar events even when their policy does not separately grant the view permission.

## Validation limits
- This remains a source-level review. Flutter format/analyze, automated tests, database integration checks, and visual QA are deferred to Stage 8.
- No test environment was created.
- No Vercel build or deployment was run.
- No merge to the default branch was performed.
