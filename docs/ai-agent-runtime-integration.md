# CODEX AI Agent Runtime Integration

## Current integration

The Flutter AI screen now uses the authenticated `codex-ai-agent-runtime` Edge Function instead of the legacy `codex-ai-assistant` Gemini endpoint and `ai_action_logs` execution path.

The deployed Production runtime source and its two shared dependencies are mirrored in this repository:

- `supabase/functions/codex-ai-agent-runtime/index.ts`
- `supabase/functions/_shared/codex-ai-tool-registry.ts`
- `supabase/functions/_shared/system_logger.ts`

The runtime is configured with JWT verification enabled. The Flutter client obtains the enabled general Operations Agent through the caller-authenticated Supabase client and invokes the Edge Function with the user's session.

## Request lifecycle

1. The user submits a prompt to the `plan` action.
2. The runtime verifies the session, `ai.view`, active employee profile, Agent scope, enabled tool registry, and each tool permission.
3. The provider returns a plan. The runtime validates every proposed tool and its input schema.
4. Read-only plans execute through the runtime. Plans containing a write action move to `awaiting_approval`.
5. A user with `ai.manage` can approve or reject the finalized plan through the `review` action.
6. Approved plans are executed through `execute` by the original requester only. A Manager/Owner can approve another employee's finalized plan, but cannot execute it under their own broader data scope; the requester executes it from their account. The run owner can cancel an eligible run through `cancel`.

The Flutter repository does not query or mutate business tables directly, apart from reading the RLS-scoped Agent run history. Server-side permissions and scope checks remain authoritative. The UI restores pending approvals and queued, approved runs from this history after navigation or refresh.

## Production tool surface and feature-branch additions

Production currently enables these five tool keys:

- `tasks.summary`
- `projects.summary`
- `clients.summary`
- `sales.pipeline.summary`
- `tasks.create`

The feature branch now adds eighteen read-only tools plus four approval-gated write tools to the code-owned registry and runtime:

- `tasks.analysis` — counts by status and priority, overdue open tasks, and upcoming due dates. It returns aggregates only, without task titles, descriptions, or assignee identities.
- `projects.analysis` — counts by status and priority, overdue open projects, and upcoming due dates. It returns aggregates only, without project names, descriptions, or client identities.
- `sales.pipeline.analysis` — counts by stage, pipeline value and probability-weighted value by currency, and expected closing-date aggregates. Won/lost opportunities are excluded; currencies are never combined.\n- `sales.opportunities.discover` — identifies recent, non-archived clients without a currently open RLS-visible sales opportunity; it returns review candidates only and never creates deals.\n- `performance.compare_periods` — compares timestamped task creation/completion, project creation, opportunity creation, and sales activity across two equal consecutive periods. It does not reconstruct historical status snapshots.\n- `sales.team_performance` — gives authorized Owners/Managers per-rep opportunity counts, new opportunities, current open pipeline by currency, and recent activity counts; it does not mix currencies or expose contact details.
- `team.workload` — team-wide task counts by status and priority, overdue and unassigned open tasks, and estimated versus actual minutes. Requires both `tasks.view` and `tasks.manage_team`; returns aggregate data only.
- `team.performance` — current-period target and actual totals grouped by department and metric, with achievement percentages. Requires `reports.view_all`; no employee identities or notes are returned.
- `company.overview` — combines aggregate task, project, client, and sales summaries only for modules the caller can view. Finance and Social Media are explicitly excluded.
- `productivity.analysis` — task completion and time-tracking snapshot under existing task RLS, with no task content or employee identities.
- `goals.review` — current-period target achievement aggregates under existing employee-target RLS, with no employee identities.
- `reports.generate` — on-demand operational snapshot combining permitted overview, productivity, and goals data; it is not saved or sent.
- `followups.suggest` — prioritizes RLS-visible overdue, upcoming, and unscheduled client follow-ups using names and dates only; it never contacts clients or sends messages.
- `quotes.draft` — creates a draft-only quotation through the existing atomic `create_codex_sales_quotation` RPC after human approval. The client must uniquely match a name visible under RLS, and approval must come from a different authorized user; it never sends or accepts a quote.
- `project.task_breakdown` — creates up to 20 tasks linked to one accessible project through a dedicated atomic, approval-gated RPC. Tasks are assigned to the requester only, and approval must come from a different authorized user.
- `tasks.create_for_team` — creates a task assigned to an active employee through a dedicated atomic RPC. Owners can assign company-wide; Managers can assign across the departments they manage; Employees cannot use it. A different authorized user must approve.
- `tasks.reassign_for_team` — reassigns one uniquely matched open task to an active employee through an atomic RPC; title, description, priority, and due date are preserved, and a different authorized user must approve.
- `clients.followups` — lists overdue, upcoming, and unscheduled clients visible under client RLS, with names and dates only.
- `clients.detail` — minimal individual client profile under RLS, excluding contact details and notes.
- `sales.opportunity.detail` — minimal opportunity detail under sales RLS, excluding client identifiers, notes, and employee identities.
- `sales.close_plan` — stage-aware suggested next steps for a visible opportunity; it never changes the deal or contacts the client.
- `tasks.blockers` — detects incomplete task dependencies and overdue blocked tasks using only dependency edges and tasks visible under current RLS.

Twenty-five corresponding AI migrations are staged in this feature branch. They have **not** been applied to Production, so these tools are not yet available to users there. They require the existing `tasks.view`, `projects.view`, and `sales.view` permissions for the first three tools, plus `tasks.manage_team` and `reports.view_all` for team workload and performance respectively. Team workload additionally rechecks `tasks.view` at execution. The twenty-two read-only analysis and lookup tools are low-risk; task creation for self, team task assignment, team task reassignment, project task breakdown, and quotation drafting are high-risk write tools and require independent human approval.

The `finance.cash.summary` database row remains disabled. The code-owned registry does not expose it. The AI screen no longer loads Finance tables or reads/writes legacy `ai_action_logs`.

## Current capability boundaries

- Tool execution currently returns structured data to the Flutter screen; a second provider pass that turns tool results into a narrative analysis has not been added.
- If one or more tool calls succeed and a later call fails, the run is marked `partial` and stores the completed results; successful writes are not rolled back. This state requires the matching branch migration before rollout. The `partial` status is included in the staged run-status constraint migration.
- Client follow-up lookup returns RLS-visible names and dates, and `followups.suggest` now includes Arabic and English message drafts. Drafts are never sent; scheduled reminders and notifications are still not created.
- Reports are generated on demand only. Weekly/daily scheduling remains unavailable while the AI worker and Cron jobs are paused.
- Team performance and productivity are current-period/current-snapshot views; historical trend analysis and period-over-period comparisons are not yet implemented.
- Team workload now includes employee-level task counts and overdue/urgent load for authorized Managers and Owners. It does not automatically reassign tasks or infer employee capacity from task counts.
- Task blocker analysis detects unresolved dependency links only; it cannot infer the real-world reason for a delay when that reason is not stored in structured data.
- Sales close plans are stage-aware operational templates, not a second AI-generated analysis pass.
- Individual Sales-rep performance, automatic opportunity discovery, and workload-balancing recommendations are not yet implemented; current Sales analysis covers existing RLS-visible opportunities and aggregate pipeline data. Arabic/English follow-up message drafts are available.
- Employee target performance now includes individual metric achievement for authorized Owners and Managers, alongside department aggregates. It is not a full performance scorecard and does not include private notes.
- Client and opportunity detail tools intentionally omit contact details, notes, and employee identities.
- Employee task assignment is limited to Owners and Managers assigning to active employees within their managed team across departments. Employees can create tasks for themselves; project breakdown tasks are assigned to the requester.

## Remaining operational gaps

The current code-owned registry contains 27 tool keys: 22 read-only tools and five approval-gated write tools. The current tool surface does not yet complete every one of the 33 requested user-facing workflows. The following need separate implementation before claiming full operational coverage:

- Scheduled client reminders/notifications and delivery scheduling; Arabic/English follow-up message drafts are available but remain manual.
- Automatic workload balancing and batch reassignment remain unavailable; a single uniquely matched task can now be reassigned after independent approval.
- Individual Sales-rep performance and automatic discovery/scoring of new sales opportunities.
- Historical trend detection and period-over-period comparisons for tasks, projects, sales, and targets.
- Root-cause analysis for delays beyond detecting unresolved task dependencies.
- Scheduled daily/weekly report delivery; current reports are on-demand only.
- A post-execution model pass that turns structured tool results into a natural-language analysis.

## Remaining planned work

The broader approved product scope contains 33 operational tasks plus general chat. All 14 logical tool groups now have an implementation path represented in the feature-branch registry and runtime; final validation and capability reconciliation remain in the QA stage. Some existing summary tools already cover parts of the requested workflows; do not create duplicate tools where a safe existing capability can be extended.

Quotation data uses the existing `sales_quotations` and `sales_quotation_items` tables. The AI draft tool calls the existing atomic `create_codex_sales_quotation` RPC; no parallel quotation schema was introduced.

## Safety and rollout boundaries

- No Supabase Production schema, row, secret, or Edge Function was changed as part of this repository integration.
- No provider request, AI run, worker, automation trigger, or Cron job was activated during implementation.
- Finance is excluded from AI context and tool access; Finance remains a CODEX business module.
- Existing legacy AI logs and records are preserved as historical data.
- Provider credentials and free-tier attestations remain server-side. The app does not contain provider API keys.
- Preview deployments may not be able to call the Production runtime until their exact origin is explicitly added to its CORS allowlist. Do not broaden the allowlist to arbitrary Vercel preview domains.
- Automated tests and final end-to-end verification remain deferred to the final QA stage, per project direction.
