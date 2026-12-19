# CODEX Completion Roadmap — Three Delivery Stages

**Working branch:** `codex/phase1-core-redesign-ai-foundation`  
**Baseline:** `phase67/employee-hr-completion`  
**Baseline commit:** `ea691493c12df40bee2733ac79fea16f371b36b4`

This roadmap governs the next completion cycle. It is an implementation plan, not a claim that the listed work is already complete.

## Non-negotiable scope

- Preserve the existing CODEX product identity and the Premium Corporate visual direction already represented in the Flutter theme, login assets, and workspace shell. Improve consistency; do not invent a different brand.
- Keep the existing social pages and social-account state unchanged. No new social-account linking, OAuth rollout, provider sync, or social redesign is included in these stages.
- There is no employee-leave/holiday-management module in scope.
- Keep Flutter + Supabase as the current application architecture. Do not migrate to Tauri as part of this completion cycle.
- Preserve current business data, existing routes, and working workflows. Replace or remove a feature only after its dependencies and use are understood.
- AI Agent capability is a core workstream in all three stages, not a final add-on.
- Do not run tests, analyzer, builds, production SQL, migrations, deployments, or merges unless separately authorized by the project owner.

## Stage 1 — Core completion, design foundation, and AI Agent foundation

### A. Baseline inventory and functional closure
1. Build a route-to-screen-to-provider-to-repository-to-table map.
2. For each module, classify capabilities as: implemented and data-backed; implemented but unverified; UI-only; incomplete; or blocked by external configuration.
3. Prioritize the daily operating loop: clients → CRM activity/opportunity → task/project → contract → invoice/payment → report.
4. Review employee/users, attendance and shifts, notifications, permissions, audit, settings, and employee workspace without adding leave management.
5. Resolve data integrity and authorization gaps only after tracing existing RLS, RPC, triggers, and application permission checks.
6. Record every remaining blocker with evidence and acceptance criteria.

### B. Product-wide design foundation
1. Retain the existing CODEX navy/blue/white identity and split login composition.
2. Standardize shared page headers, content widths, spacing, typography, surfaces, cards, tables, forms, dialogs, empty states, loading states, and error states.
3. Standardize the responsive workspace shell across wide desktop, compact desktop/tablet, and phone layouts.
4. Verify RTL and LTR behavior at the component and page level; do not force RTL globally on English pages.
5. Preserve light/dark/system theme behavior and user preferences.
6. Refactor screens incrementally around shared components; do not change business logic as a side effect of visual cleanup.

### C. AI Agent foundation
1. Inventory the existing assistant Edge Function, `ai_action_logs`, `execute_codex_ai_actions`, `review_codex_ai_action`, AI permissions, secrets, and current UI.
2. Define explicit Agent identity/profile, capability/tool registry, conversation/session, memory, run/execution, approval, and audit boundaries. Reuse existing tables and RPCs where they already meet the requirement.
3. Define memory classes: session context, user-approved durable facts, and retrieved business context. Business records must remain sourced from authorized live data, not copied into unrestricted prompt memory.
4. Every tool must declare its permission, input schema, read/write classification, and approval requirement.
5. Default to read-only. Mutations require a preview, a recorded approval where required, a server-side permission check, idempotency protection, and an audit trail.
6. Keep model/provider secrets server-side. Never put Gemini or service-role secrets in Flutter or client bundles.
7. Deliver a first useful Agent workflow: summarize an authorized business view, identify a concrete issue, propose next steps, and prepare (but not silently perform) an action.

### Stage 1 acceptance criteria
- A verified module inventory exists and each P1 gap has an owner and acceptance test.
- The primary client-to-cash workflow is traced end-to-end with known blockers explicitly identified.
- Shared design tokens and shell components are used consistently by the first migrated screens.
- The login and workspace visual direction matches the existing CODEX reference assets and theme.
- AI Agent permissions, tools, memory boundaries, approvals, and audit behavior are documented and implemented only where the current schema safely supports them.
- No social integration scope, leave module, production migration, or deployment is introduced.

## Stage 2 — Operational workflows and AI execution

### A. Business operations
1. Complete CRM pipeline, client activities, assignment, follow-up, and sales opportunity workflows.
2. Complete task/project ownership, status transitions, due dates, project lifecycle, and team visibility.
3. Connect contracts, invoices, payments, and project-level income/cost reporting with a consistent financial source of truth.
4. Close employee workspace and attendance edge cases based on agreed company rules; explicitly decide overnight shifts, breaks, overtime, and absence finalization before implementing them.
5. Complete knowledge review/publication and support-ticket workflows only after confirming the intended operational process.
6. Remove dead-end UI actions and ensure every visible action has a real, permission-checked outcome.

### B. AI Agent operations
1. Introduce controlled tools for client lookup, CRM summaries, task creation proposals, task assignment proposals, project status summaries, and report generation.
2. Add explicit human approval for all write actions and sensitive business operations.
3. Add run status, retries, timeouts, idempotency, cancellation, and failure recovery.
4. Add scoped memory retrieval with source references, retention rules, and user controls.
5. Support specialist Agents only where a real separate responsibility and permission boundary exists; avoid decorative or duplicate Agents.
6. Connect the Agent to the CODEX workspace without granting it privileges beyond the signed-in user and explicit server-side policy.

### C. Design rollout
1. Migrate every business screen to shared design components.
2. Normalize tables, filters, detail views, edit forms, and responsive behavior.
3. Add consistent feedback for success, validation, permission denial, empty data, loading, and network failure.
4. Keep social screens untouched.

### Stage 2 acceptance criteria
- The primary operational workflows can be completed without manual database intervention.
- Every mutation has server-side authorization and an auditable actor/source.
- AI can prepare and execute only approved actions within the current user's allowed scope.
- No UI-only placeholder is presented as a completed capability.

## Stage 3 — Intelligence, reliability, and release readiness

### A. Management intelligence
1. Deliver role-aware KPI dashboards and consistent report definitions.
2. Add Agent activity, run history, approvals, tool usage, latency, failure, and cost visibility.
3. Provide business explanations with traceable source records and clear separation between facts, estimates, and model-generated suggestions.

### B. Reliability and security
1. Re-review RLS, grants, SECURITY DEFINER functions, Storage access, auth settings, session handling, and per-user permission overrides.
2. Validate backup coverage, retention, restore procedures, and a documented restore drill.
3. Review rate limits, observability, error reporting, queue/retry behavior, and data retention.
4. Verify Arabic/English, RTL/LTR, light/dark/system, keyboard accessibility, and responsive layouts.
5. Decide and implement offline support only as a separately scoped architecture change; the current product is online-only.

### C. Release readiness
1. Verify Web, Windows, and Android release pipelines and signing requirements.
2. Separate Preview validation from Production rollout.
3. Confirm secrets and environment variables per environment without exposing privileged credentials.
4. Produce a release checklist, rollback plan, known-issues list, and owner sign-off.

### Stage 3 acceptance criteria
- Restore readiness is demonstrated, not assumed.
- Security and permission checks are reviewed with evidence.
- Agent actions, cost, and failures are observable.
- All supported platforms have verified release artifacts before being called production-ready.
- Production deployment occurs only after explicit owner approval.

## Current known baseline facts

The latest recorded production inventory found 75 public tables with RLS enabled on all 75, 211 policy rows, and three multiple-permissive-policy findings in attendance shift tables. The inventory also recorded 17 authenticated-executable SECURITY DEFINER functions for continued review; this is a review item, not proof of an exploitable vulnerability.

The same inventory found that many operational tables were empty at the time of inspection (including tasks, projects, sales opportunities, invoices, contracts, and payments), while 264 clients existed and were all in the `new` status. These counts must be refreshed before release decisions.

The social accounts were recorded as `link_only`, with no confirmed OAuth connection. Social pages are intentionally out of scope for this roadmap and must remain as they are.

## Working discipline

For every module: **Inventory → implement only evidenced gaps → review → record acceptance**.  
For every database change: create and review a migration on this branch first; never apply it to Production without separate approval.  
For every release: do not merge to `main` or deploy Production without separate approval.  
Automated tests, analyzer, and builds remain off until the owner explicitly authorizes them.
