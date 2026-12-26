# CODEX — Final Completion, Verification & Launch Roadmap

**Repository:** `karimmohammedkadry-alt/codex-ai`  
**Working branch:** `codex/phase1-core-redesign-ai-foundation`  
**Status date:** 2026-12-21

This roadmap replaces the previous eight-stage sequence with five final stages. It does not claim that any stage is complete merely because its checklist has been written.

## Stage 1 — Phase 7 implementation: closed; release checks transferred to Stage 3

**Status: Implementation pass complete.**

The deferred Logs UI implementation was completed as the final Phase 7 implementation item. The Production Audit Logs RLS predicate and default role permissions were also checked read-only. Production-domain/CORS confirmation and runtime permission behavior are not claimed complete; they are explicit Stage 3 review items.

**Implementation delivered:** production migration and three Edge Function deployments are recorded in the Phase 7 audit; the deferred Logs UI is now implemented, and the Audit Logs RLS predicate/default role permissions were checked read-only.

**Stage 3 handoff checks:** reconcile source and Production inventories; confirm the real frontend CORS origin; re-review outstanding Security/Performance Advisor findings; complete runtime Owner/Admin/Member permission coverage where safely possible. Member runtime coverage is currently unavailable without a legitimate Member account or approved safe verification route.

The user has accepted remaining on Supabase Free without backups. Backup/restore readiness remains explicitly unverified and is a launch risk, not a completed control. No production restore, destructive data operation, paid-plan change, or unapproved production migration was performed.

**Implementation exit:** the Phase 7 code/configuration work, including the final Logs UI item, is committed. Remaining operational evidence is deliberately assigned to Stage 3 and is not represented as release readiness.

## Stage 2 — Phase 8 source consolidation: closed; device verification transferred to Stage 3

**Status: Source implementation pass complete.**

Responsive source passes 1–8 are committed. This closes the current source-editing scope for Phase 8, not visual/device certification. All physical/device and viewport verification is moved into Stage 3.

**Implementation delivered:** responsive source passes 1–8 are committed across navigation, page headers, metric cards, filters, action rows, lists, dialogs, sheets, forms, long-content states, and Logs screens.

**Stage 3 visual handoff:** verify Arabic RTL and English LTR; light/dark contrast; touch targets; keyboard/safe areas; reduced motion; and Desktop, Tablet, and Android at representative viewports. Preserve the approved white/light default, black surfaces, electric-blue accent, role-based navigation, and existing business data/integrations.

**Exit evidence:** source review plus later visual/device evidence from Stage 3. Source edits alone do not establish visual completion.

## Stage 3 — Comprehensive review, defect discovery, and test execution

- Establish a read-only inventory of routes, features, permissions, database operations, Edge Functions, integrations, and environment configuration.
- Run formatting, static analysis, dependency checks, and builds for supported targets.
- Run unit, widget, integration, and database/RLS permission tests where a safe test target is available.
- Execute role matrix checks for Owner, Admin, Employee/Member, inactive users, and denied actions.
- Exercise login, session expiry, OAuth callback, content operations, CRM, sales, invoices, projects, tasks, attendance, notifications, and AI permission boundaries.
- Run Desktop, Tablet, and Android smoke checks; verify RTL/LTR, theme, reduced motion, keyboard, and narrow widths.
- Capture every finding with severity, affected area, reproduction steps, expected/actual behavior, and evidence.
- Never use real customer records or production credentials as test fixtures. If safe isolated execution is unavailable, mark the test blocked rather than silently testing Production.

**Exit evidence:** reproducible test report, complete defect register, and explicit list of blocked checks.

## Stage 4 — Resolve all findings and close remaining gaps

- Prioritize defects: critical security/data loss, high functional failures, medium UX/accessibility, then low-priority polish.
- Fix each confirmed issue at its correct layer: UI, state management, API/Edge Function, database/RLS, or configuration.
- Add regression coverage for every fixed defect where feasible.
- Re-run the relevant failed checks and the full regression suite after fixes.
- Reconcile migrations and deployed function versions; prepare release notes and rollback instructions.
- Do not mark a defect fixed until the correction is verified by the relevant test or evidence.

**Exit evidence:** no unresolved release-blocking defects; all remaining accepted issues have explicit owner acceptance and documented impact.

## Stage 5 — Final release and launch

- Obtain explicit launch approval for the exact production actions.
- Confirm final commit, release tag, environment variables, frontend origin/CORS, Supabase migration state, Edge Function versions, permissions, and release notes.
- Confirm operational readiness and the owner's accepted backup/restore risk immediately before release.
- Merge to the production branch and deploy only after explicit approval for each protected action.
- Perform post-deployment smoke checks, monitor service health, and verify login and core workflows without exposing user data.
- Keep rollback steps ready and document the deployed version.

**Exit evidence:** approved production deployment, post-launch verification report, and recorded release version.

## Non-negotiable execution boundaries

- No merge to `main`, Vercel build/deployment, or production launch action without explicit approval for that exact step.
- No separate test environment is to be created unless the owner changes that decision. If a test cannot be run safely without one, report it as blocked.
- Do not run build, analyzer, or tests before Stage 3; they are deliberately grouped in the comprehensive verification stage.
- No paid Supabase upgrade and no backup creation under the current owner decision.
- Preserve existing Social accounts, connections, tokens, and content.
- No Payroll, Leave Management, electronic signature, or standalone Document Center.
- The deferred Logs UI implementation was completed as the final implementation item of Stage 1 (the old Phase 7); its authorization and responsive behavior still require Stage 3 verification.

## Current status after the Phase 7/8 implementation passes — 2026-12-21

- Stage 1 / previous Phase 7: implementation pass closed, including the deferred Logs UI. Production migration and three Edge Function deployments remain recorded as completed; CORS origin and runtime-role evidence move to Stage 3.
- Stage 2 / previous Phase 8: responsive source pass 8 committed, including audit/system logs, project metrics, sales/social labels, and attendance action rows. Visual/device checks move to Stage 3.
- Stage 3–5 remain the next work. No build, analyzer, automated tests, comprehensive runtime review, defect-fix campaign, merge, or launch has been performed yet.

### Stage 3 progress update — 2026-12-21

- Initial source/Production inventory and first defect-discovery pass completed; see [Stage 3 Comprehensive Review Register](STAGE3_COMPREHENSIVE_REVIEW_REGISTER.md).
- Confirmed a critical source-level compile blocker in `lib/app/app_shell.dart`: the page-transition helper references an undefined `context`.
- Confirmed an outdated sidebar color test and a tautological profile test; broad integration coverage is missing for several major modules.
- Production inventory currently reports 173 migration ledger entries, 11 active Edge Functions, 2 active Owners, 1 active Admin, and no active Member.
- Supabase Advisor currently reports 26 authenticated SECURITY DEFINER warnings, 3 multiple-permissive Attendance policy warnings, 20 unindexed foreign keys, 119 unused indexes, and leaked-password protection disabled on the Free plan. Findings are recorded with context in the register.
- Executable Flutter analyzer/tests/builds remain not run: no Flutter/Dart SDK or checked-out repository is available in this execution container; the available CI workflow has no run for the development branch and no workflow-dispatch action is exposed here. No PR/main push was created to trigger it.
- Stage 3 remains **in progress**. Stage 4 must fix the confirmed compile blocker and stale/weak tests before the full verification suite can be considered meaningful.

### Stage 3 progress update — Production function reconciliation

- Read-only comparison completed for all 11 active Production Edge Functions against the development branch `index.ts` files.
- Six functions match exactly; five have source drift. The highest-risk mismatch is `codex-create-user`: Production currently allows three Vercel origins while the branch source allows only one. Two functions lack the branch's newer shared logger import, the deployed weekly PDF function lacks newer attendance metrics, and the AI Assistant has a two-character prompt escaping difference.
- These mismatches are documented in the Stage 3 register. No Edge Function was redeployed. Production allowlisted origins and existing Social connections must be preserved during reconciliation.
- Stage 3 remains **in progress**; source inventory is not a substitute for executable verification. Flutter tests/analyzer/build are still blocked by the absence of a local SDK and the lack of a connected workflow-dispatch action.


### Stage 3 progress update — source review pass 2

- Rechecked employee department creation/edit controls against the account-creation Edge Function. The internal department key `social` is intentionally displayed as “Media”; both sides agree, so no department migration is warranted.
- Reconfirmed the AppShell page-transition helper's undefined `context` reference and its three call sites. It remains an unresolved Stage 4 compile blocker.
- This pass was read-only apart from this documentation update. No production data, migrations, Edge Functions, deployments, builds, or tests were changed/run.


### Stage 3 progress update — source review pass 3

- Reviewed client-side AccessPolicy and account creation boundaries.
- Confirmed `manageUsers` remains Owner-only in client navigation policy, but backend RLS remains the authorization source of truth.
- Identified two weak Profile tests that are tautological and do not test the behavior their names claim.
- Recorded a CORS source-vs-production reconciliation item for `codex-create-user`; no deployment or production change is authorized by this review.
- Confirmed department identifiers match across UI and Edge Function.
- No builds, tests, analyzer, Production mutations, or deployments were run.


### Stage 3 progress update — source review pass 4

- Reviewed Sales Pipeline, invoice creation, payment collection, receipt upload, and payment reversal paths against the relevant SQL migration implementations.
- Confirmed server-side permission checks and transactional/row-locking controls in the reviewed sales and finance RPCs.
- Recorded a medium UI validation defect: payment and reversal forms accept more than two decimal places although the database rejects such amounts.
- Recorded a contract duplicate race as schema-confirmation-required; actual Production uniqueness must be checked read-only before classifying it as a confirmed defect.
- No Production writes, financial transactions, migration applications, Edge Function deployments, tests, builds, or analyzer runs occurred.


### Stage 3 progress update — source review pass 5 (Social Hub)

- Reviewed social account management, OAuth start/callback, Vault token storage, scheduled sync, provider sync worker, granular content permissions, and content lifecycle transitions.
- Confirmed OAuth state hashing/expiry/single-use, owner permission revalidation, server-only token storage, and guarded lifecycle transitions.
- Recorded inactive-account sync and OAuth callback active-state revalidation gaps.
- Confirmed that current scheduling is internal planning only; the reviewed scheduler syncs insights and does not dispatch posts to providers. This must be resolved explicitly before claiming auto-publishing at launch.
- Recorded scale risk from serial per-account syncs under one 120-second cron HTTP timeout.
- No Production writes, provider requests, account/token changes, deployments, builds, analyzer runs, or tests occurred.


### Stage 3 progress update — source review pass 6 (Social data completeness)

- Verified metric basis semantics for daily-period versus lifetime-snapshot values.
- Found that Facebook and Instagram provider sync fetch only the first 100 posts/media items and do not follow pagination, unlike the bounded TikTok pagination path.
- Recorded the historical-data completeness gap as ST3-013 for Stage 4 remediation.
- No Production or provider-side changes; no sync execution, builds, analyzer runs, or tests.


### Stage 3 progress update — source review pass 7 (Attendance)

- Reviewed self check-in/check-out triggers, attendance correction path, shift overlap enforcement, schedule generation, and calculated attendance metrics.
- Confirmed database-side self-attendance constraints and advisory-lock protection for overlapping assignments.
- Recorded a workflow atomicity gap: assignment insertion and schedule generation are separate transactions, so schedule-generation failure can leave a partial assignment.
- Confirmed current scope excludes overnight shifts, overtime, break deductions, payroll and Leave Management.
- No Production data writes, employee attendance changes, builds, analyzer runs, or tests occurred.


### Stage 3 progress update — source review pass 8 (AI Agents and Automation)

- Reviewed AI Agent authentication, tool registry, permission enforcement, department scoping, memory isolation, approval integrity, execution/cancellation locking, and the atomic task-create RPC.
- Confirmed the current AI tool registry has read-only aggregate tools plus one controlled task-create mutation.
- Reviewed automation event triggers and the final migration sequence. The current engine executes matching rules synchronously inside the originating database transaction; the earlier queue enqueue trigger is removed.
- Recorded synchronous automation processing as a scale/latency risk and the UI's missing condition/multi-action editor as a capability gap.
- No AI/automation execution, Gemini request, Production write, deployment, build, analyzer run or test occurred.


### Stage 3 progress update — source review pass 9 (AI Assistant)

- Reviewed assistant authentication, RLS-scoped context retrieval, Gemini prompt/output handling, proposed action validation, approval and execution RPCs.
- Confirmed aggregate-only model context, currency separation and explicit distinction between net cash movement and profit.
- Recorded ST3-017: fixed query row caps are aggregated without truncation/completeness metadata, creating a risk of understated metrics on larger datasets.
- No Gemini calls, AI actions, data exports, Production changes, deployments, builds, analyzer runs or tests occurred.


### Stage 3 progress update — source/Production review pass 10 (AI Agent RPC and Automation)

- Rechecked Agent runtime, tool registry, memory scope, approval flow, cancellation, task-create idempotency, and the corresponding Production RLS/RPC definitions.
- Confirmed a boundary mismatch: the Edge Function enforces Agent department scope, but the authenticated callable `request_codex_ai_agent_run` RPC and run INSERT policy do not. Recorded as ST3-018; current evidence supports unauthorized run/approval-record creation, not tool execution or business-data disclosure.
- Compared Production Automation rule validation and event execution limits. The validator accepts up to 10 actions while the processor rejects more than 5, so accepted rules with 6–10 actions fail at runtime. Recorded as ST3-019.
- Confirmed the automation engine's supported event triggers, read-only automation run history policy, and the current synchronous in-transaction execution path.
- Review was read-only. No AI/Automation run, Gemini call, task, notification, business event, Production write, migration, deployment, build, analyzer, or test was performed.


### Stage 3 progress update — source review pass 11 (Integrations and infrastructure egress)

- Reviewed the API integration test Edge Function, Vault-backed credential flow, infrastructure monitor Edge Function, redirect handling, DNS validation, and relevant UI configuration.
- Confirmed useful restrictions: authenticated permission checks, HTTPS-only targets, rejection of credentials/query/hash in integration URLs, A/AAAA validation, redirect limits, and cross-origin redirect blocking for credential-bearing integration checks.
- Recorded ST3-020: both outbound-check functions validate DNS and then fetch by hostname without pinning the connection to the validated IP set. This creates a potential DNS-rebinding/TOCTOU SSRF path; the integration-check path may send Vault-retrieved credentials. No exploit was attempted and no endpoint was contacted.
- No integration secrets, monitor settings, Production data, functions, migrations, deployments, builds, analyzer, or tests were changed/run.


### Stage 3 progress update — source/Production review pass 12 (Communications and Audit)

- Reviewed internal chat, chat attachment UI and private Storage bucket, notification repository/page, audit log page, Knowledge Base revision display, and corresponding Production RLS, triggers, bucket limits, and constraints.
- Confirmed message content/sender fields are immutable in a database trigger; recipient read receipts are one-time and server-timestamped. Private chat attachments are bound to message membership and restricted by bucket size/MIME limits.
- Confirmed recipient-scoped notifications and `audit.view`-scoped audit log reads.
- Recorded ST3-021: Audit Log UI only loads the newest 300 records and searches locally, with no pagination.
- Recorded ST3-022: Chat UI only loads the newest 150 messages per conversation, with no older-history pagination. Unread aggregation also caps at 5,000 rows.
- Notification view is currently capped at 200 rows; task categories route to Tasks.
- Review was read-only. No messages, attachments, signed URLs, notifications, audit records, or knowledge articles were created or modified. No Production migration, deployment, build, analyzer, or test was run.


### Stage 3 progress update — source/Production review pass 13 (User lifecycle and RBAC)

- Reviewed Production RLS on user/permission tables, Owner-only role/permission/template RPCs, active-owner protections, account triggers, and the employee-management UI/repository.
- Confirmed direct RBAC table writes are not exposed through user-facing RLS policies; mutation paths use Owner-gated SECURITY DEFINER RPCs, and `users.manage` cannot be delegated.
- Recorded ST3-023: role changes update only the role. Promoting a Member to Admin does not clear the previous department or department-specific template assignment; the permission resolver can continue applying that template. The UI also does not request a department transition during role change.
- Confirmed the disabled-account role resolver returns `disabled`, avoiding a NULL comparison bypass in the Owner-only checks reviewed.
- Review was read-only; no account, role, permission, template, or assignment was modified. No migration, deployment, build, analyzer, or test was run.


### Stage 3 progress update — source/Production review pass 14 (Reports and Excel export)

- Reviewed Reports page data gating, Owner weekly report UI and Storage policy, client Excel export helper, import/export RPCs, and Production RLS.
- Confirmed Owner-only weekly report storage access and permission-checked, atomic client import.
- Recorded ST3-024: the ClientsPage's private Excel export helper has no call site or visible export control. If reconnected as-is, it generates the workbook before checking export permission and treats export-audit failure as a warning rather than blocking sharing. The Production audit RPC itself correctly checks export permissions, but that does not prevent the current helper from sharing a file when the RPC rejects.
- No client data was exported/imported or shared; no report was generated/downloaded. Review was read-only, with no Production migration, deployment, build, analyzer, or test.


### Stage 3 progress update — source review pass 15 (System diagnostics)

- Reviewed the Owner-only System Logs page, in-memory client logger, shared Edge Function logger, and relevant OAuth/weekly-report error paths.
- Confirmed the UI explicitly describes the current-session-only, 500-entry diagnostic buffer and does not present it as server-log history. Common credential patterns are redacted before client retention; server logger output is bounded and structured.
- No new defect was added. Server-side function logs remain in Supabase's logging facility and are not aggregated into the in-app page; this is a documented operational limitation.
- Review was read-only. No logs were cleared or server log content retrieved. No Production data/settings, migration, deployment, build, analyzer, or test was changed/run.


### Stage 3 progress update — source/Production review pass 16 (Routing, search, and calendar)

- Reviewed the router redirect guard, route-to-permission map, workspace search, expanded/collapsed desktop navigation, and repository feature/route inventory.
- Confirmed navigation filtering is applied to individual expanded sidebar items and to the page-search index.
- Recorded ST3-025: if an Owner disables `home.view` for a Member/Admin, the router redirects denied routes to `/home`, then the same guard denies `/home` and redirects to itself. Production permission RPC allows this known permission to be disabled; current role/department defaults remain true.
- Recorded ST3-026: current workspace search only matches a static list of 25 page labels/keywords and navigates to routes; it does not search business records.
- Recorded ST3-027: no unified Calendar route or feature module exists in the current branch, despite the approved product scope.
- No Production permissions or data were modified. No build, analyzer, test, deployment, or Vercel action was run.


### Stage 3 progress update — source/Production review pass 17 (Tasks and Projects)

- Reviewed task repository dependency checks, project workspace/lifecycle source, Production task/project RLS, dependency constraints, and task update triggers.
- Confirmed task and project visibility is scoped by ownership/team membership and management permissions; dependency graph validation rejects cross-project links and cycles.
- Recorded ST3-028: the Flutter repository validates predecessor completion/start/lag before moving a task to In Progress or Done, but the Production task update policy and `guard_task_update_fields()` trigger do not enforce dependency satisfaction. An authorized direct API update can bypass this client-only business rule.
- Stage 4 remediation: enforce dependency transition rules in a database trigger or atomic RPC with row locks; retain UI validation for feedback.
- Review was read-only. No task/project/dependency rows or automations were modified or triggered. No migration, build, analyzer, test, deployment, or Vercel action was run.


### Stage 3 progress update — source/Production review pass 18 (CRM, Sales, Contracts, and Invoices)

- Reviewed CRM combined timeline behavior, Sales pipeline owner/stage changes, quotation creation/status transitions, quote-to-invoice conversion, contract creation, and contract-to-project conversion.
- Confirmed quotation creation and invoice conversion are transactional; quote-to-invoice locks the quotation, requires accepted status and line items, and prevents a second active invoice. Confirmed Production unique constraint on contract number.
- Recorded ST3-029: the Sales opportunity owner RPC validates the active caller but does not validate that the target employee is active. The foreign key only checks existence in app_users. Stage 4 should reject inactive targets transactionally.
- Recorded ST3-030 as informational/no defect: CRM merges client and Sales activities but disables CRM mutation controls for Sales-origin rows; Sales page owns those updates.
- No customer or financial data was modified. No Production migration, build, analyzer, test, deployment, or Vercel action was run.


### Stage 3 progress update — source/Production review pass 19 (Invoice lifecycle)

- Reviewed invoice UI lifecycle, Production invoice RLS, status guard trigger, payment recording RPC, reversal review RPC, and invoice-delete protection.
- Confirmed payment recording/reversal and status transitions have database-side transaction and integrity checks.
- Recorded ST3-031: finance managers can directly update issued invoice commercial fields under the broad `finance.manage` update policy; the invoice trigger protects paid amount and status transitions but does not make client/number/currency/totals/dates/quote-contract linkage immutable after issue.
- Stage 4 remediation: define and enforce an amendment/reissue policy at the database boundary, preserving audit history and payment/reversal invariants.
- No Production data or schema was changed. No build, analyzer, test, deployment, or Vercel action was run.


### Stage 3 progress update — source/Production review pass 20 (Finance export)

- Compared finance panel export visibility with the Production export-audit RPC.
- Recorded ST3-032: the UI enables finance report export for `finance.view` or `finance.manage`, but the server-side `log_client_export(report)` RPC requires `reports.view`. Since audit logging is awaited before sharing, valid finance users without Reports permission cannot complete the export.
- Stage 4 remediation: align UI and RPC on one explicit finance-export permission while preserving RLS-scoped data reads.
- No export, Production data/schema change, build, analyzer, test, deployment, or Vercel action was performed.


### Stage 3 progress update — source/Production review pass 21 (Subscriptions lifecycle)

- Reviewed the current subscription editor/list, Production table constraints/RLS/audit trigger, and active cron.job inventory.
- Recorded ST3-033: recurring subscription data is currently tracked manually. There is no scheduled expiry/renewal/reminder processing or automatic invoice/payment creation, and the UI does not expose the existing end_date field.
- This is a Medium capability gap if CODEX is expected to operate a full recurring billing lifecycle; otherwise the module must be explicitly described as manual subscription tracking.
- Confirmed subscription permission resolution rejects inactive users because current_firebase_uid() returns NULL for inactive accounts.
- Review was read-only. No Production data, schema, cron, secrets, functions, or migrations were changed; no build, analyzer, tests, or deployment ran.


### Stage 3 progress update — source/Production review pass 22 (Infrastructure monitor reliability)

- Read-only review of the last 24 hours of Production logs found 16 HTTP 503 responses from scheduled check-infrastructure invocations. The corresponding 168 recorded infrastructure checks were all up; the active Production Web monitor was currently up (HTTP 200, 64 ms).
- Recorded ST3-034 as an operational reliability observation: intermittent scheduled monitor invocation failures may create missed check intervals. Root cause is not established and the 503s are not being reported as confirmed website downtime.
- Refreshed Supabase Advisor counts: 26 authenticated SECURITY DEFINER warnings, 1 private-table RLS INFO, 1 leaked-password protection warning, 20 unindexed foreign keys, 119 unused indexes, 3 multiple-permissive Attendance policy warnings, and no Health Advisor findings.
- No Production changes, deployments, builds, analyzer runs, or tests occurred.


## Stage 4 execution update — 2026-12-21

Applied and source-versioned Production migrations:
- `20261221174514_codex_stage4_integrity_scope_guards`
- `20261221175908_codex_infrastructure_monitor_retry`
- `20261221180554_codex_attendance_policy_index_cleanup`

Verified fixes include role/template cleanup, AI department scope, automation action limits, task dependency enforcement, issued-invoice immutability, active sales-owner validation, payment precision, export permission/audit, access-denied routing, inactive social-account checks, and pinned-IP HTTPS requests.

Verification:
- Flutter Analyzer and unit/widget tests PASS.
- Flutter Web and Windows release builds PASS.
- Deno type-check for all 12 Edge Functions and pinned HTTPS network test PASS.
- Android APK build is retrying after an initial Android NDK download/archive error.
- Production role/RLS checks used rolled-back fixtures; no test accounts remain.
- Performance Advisor now reports zero unindexed foreign keys and zero multiple-permissive Attendance policies.
- Infrastructure cron retries every minute with per-monitor interval filtering; observed scheduled HTTP 200 responses and monitor status UP.

Not yet launch-cleared:
- Android APK artifact and physical-device smoke test.
- Vercel Preview verification, then Production deployment.
- Provider-side scheduled publishing and live OAuth/provider validation.
- 24-hour observation of infrastructure monitoring after retry change.
- Backup/restore remains unverified by the user's explicit choice; leaked-password protection is unavailable on the Free plan.
- Audit/chat pagination and unified calendar remain follow-up scope items unless promoted to launch requirements.

Stage 4 remains in progress. Stage 5 is not complete until Android, Vercel Preview, and remaining launch gates are resolved.
