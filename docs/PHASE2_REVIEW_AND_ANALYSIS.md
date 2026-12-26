# CODEX — Phase 2 Review & Analysis Report

**Date:** 2026-12-21  
**Branch:** `codex/phase1-core-redesign-ai-foundation`  
**Reviewed head:** `a653d45f80c7863383e121abf9cd7ba58ea5c1b0` (Phase 2 review baseline)  
**Purpose:** analyze Stage 1 discovery results and the existing Stage 3 defect register before starting the dedicated remediation phase.

## 1. Review boundary

This is a source and repository review. It is not a runtime acceptance test and does not certify current Production state. No Flutter/Dart/Deno tests, analyzer, build, Supabase SQL, Production migration, Edge Function deployment, Vercel action, merge, or release was performed. Social connections, tokens, accounts, and data were not changed.

The previous Stage 3 register contains a mixture of historical findings, later remediation notes, and current limitations. Findings are therefore reclassified below rather than copied forward as if all were still open.

## 2. Stage 1 critical findings — current disposition

| Finding | Current source evidence | Phase 2 assessment |
|---|---|---|
| IPv6 public-address validation could permit SSRF targets | `pinned_https.ts` now pins connections to supplied DNS results and verifies TLS using the original hostname. However, `isPublicIpAddress` still uses a first-hextet range check and only excludes a few IPv6 prefixes. It accepts special-purpose ranges such as `2001:2::/48`, `2001:10::/28`, and `3fff::/20`; it also does not fully validate IPv6 syntax before classifying. Existing tests do not cover these ranges. | **OPEN — P1 security**. The pinned transport materially reduces DNS-rebinding risk, but the address classifier is not a complete public-unicast validator. |
| Active-account migration did not include Storage | Current migration `20261214203842_enforce_active_account_in_non_social_rls.sql` explicitly includes `storage.objects` and excludes policies referencing Social. | **SOURCE FIX PRESENT**. Current Production policy definitions were not re-read in this pass, so live application remains unverified. |
| HTTPS timeout could leave a connection open | Current `pinnedHttpsRequest` closes the TCP connection on TLS-handshake timeout, closes TLS on request timeout, and closes the connection in `finally`. | **IMPLEMENTATION APPEARS ADDRESSED**. No deterministic timeout/connection-cleanup regression test exists in the current test file; runtime behavior remains unverified. |

## 3. Current test and build confidence

### Confirmed source issues
- `test/profile_module_test.dart` still contains a tautological assertion: it compares the literal string `sessionUserProvider` with itself. It does not verify that profile mutations use the authenticated session identity.
- The repository inventory still has no dedicated integration regression suites for several high-value workflows: sales/quotes/invoices/payments, project dependencies, contracts, attendance scheduling, AI approval/execution, automation, integrations, infrastructure, audit logs, and employee permission-template workflows.
- `supabase/functions/tests/pinned_https_test.ts` covers a small collection of IPv4/IPv6 examples and an external `example.com` request. It does not cover special-purpose IPv6 blocks, mixed public/private DNS answers, redirect rebinding, timeout cleanup, or deterministic connection failures.
- Current branch CI has no push-run result for the reviewed head. The previous successful CI records in the review register refer to older commits and cannot certify this head.

### Historical blockers now resolved in source
- The AppShell page-transition helper now accepts `BuildContext context`, and its call sites pass the context. The earlier undefined-context finding is no longer present in current source.
- The desktop sidebar test now expects the approved `0xFF080A0F` color. The obsolete navy assertion is corrected.

### Test status
No tests or builds were run in this pass. Source-level test inventory and assertion review must not be described as passing test execution.

## 4. Defect register — prioritized analysis

### P1 — security / data integrity / release confidence
1. **IPv6 SSRF classification remains incomplete** — continue with a strict parser and IANA special-purpose range policy, then add deterministic positive/negative test vectors.
2. **Critical business-flow regression coverage is absent** — add focused repository/RPC/UI tests during Stage 3; keep live integration scenarios blocked until a safe isolated target is available.
3. **Automation execution is synchronous inside the originating database transaction** — a slow or failing action can increase transaction duration and couple business writes to downstream work. Review idempotency, event capture, and bounded outbox/worker design before changing architecture.
4. **AI analytics can silently aggregate capped query results** — metrics and conclusions need explicit completeness/truncation semantics or database-side aggregate/count queries.
5. **Task dependency enforcement requires server-side authority** — later Stage 4 notes report a Production guard was applied; current branch SQL/RPC and live state still need exact revision-to-Production reconciliation before treating it as fully closed.
6. **Issued invoice commercial immutability** — later Stage 4 notes report a Production fix, and current branch has subsequent integrity migrations. Treat as source-remediated in part; verify exact live trigger/RPC definitions before release.

### P2 — operational completeness / reliability
1. **Subscription renewal is manual tracking, not recurring billing** — the register explicitly records no automatic renewal invoice/payment/reminder job. This is a product-scope limitation, not an authorization defect. Current UI exposes end date; the recent lifecycle guard protects status transitions but does not implement billing automation.
2. **Social scheduled publishing is not provider dispatch** — scheduled content must not be represented as published. Provider support, scopes, idempotency, and retry behavior remain a product/release decision.
3. **Social sync remains bounded and may leave older history uncollected** — the reviewed register says Meta pagination is capped at three pages per run and reports remaining history. This is partial coverage by design until continuation/cursor processing is defined.
4. **Social sync scheduling and provider round-trip validation** — the prior register records serial execution and outstanding live OAuth/provider validation. No such round-trip was performed in this pass.
5. **Attendance assignment and schedule generation are separate operations** — review whether the workflow has a transaction or compensating rollback that preserves audit evidence.
6. **Audit log and chat history are capped without complete history navigation** — the register records 300 audit rows and 150 chat messages with no pagination path. This affects data completeness and user operations.
7. **Unified calendar is absent** — this is a scope gap, not a runtime defect.
8. **Infrastructure monitor had intermittent scheduled 503s** — the register reports a retry/schedule adjustment and consecutive 200s, but also says the original root cause was not conclusively established and a 24-hour observation was required. Do not call this fully closed without current monitoring evidence.

### P3 — UX / maintainability / capability
1. **Profile test tautology** — replace with behavior coverage.
2. **Automation editor has no condition builder and exposes one action** — decide whether this is an approved product limitation or a feature gap.
3. **Workspace search scope** — later branch work adds cross-entity search for clients, tasks, and projects. Do not describe it as universal/global search across all modules.
4. **CRM sales-origin timeline entries are intentionally read-only in CRM** — not a defect; preserve ownership in the Sales module.
5. **Owner-only weekly report permission** — the register concludes the missing role-permission catalog row is intentional because the page also enforces Owner role. No fix indicated.

## 5. Migration and Production reconciliation

- The current development branch contains **188 migration SQL files**.
- The previous Stage 3 report's Production migration-ledger counts (173, then 176) refer to earlier snapshots. They are historical and cannot be compared directly with the current 188-file branch.
- The current pass confirmed the active-account migration source includes `storage.objects`; it did not query current Production policies or migration ledger.
- The current source contains multiple later finance/contract/payment integrity migrations. Their existence in GitHub does not prove they have been applied to Production.
- No blanket migration push is authorized. Any future Production migration requires exact per-migration review and explicit approval.

## 6. Stage 2 conclusion

**Stage 2 status: analysis substantially completed at source level; live/runtime verification remains explicitly unverified.**

The highest-priority item to carry into Stage 3 is the incomplete IPv6 public-address classifier, despite the surrounding DNS-pinned transport work. The next major confidence gap is the lack of meaningful regression coverage for core workflows and the tautological profile test.

The following should not be reopened as fresh defects without new evidence: the AppShell undefined-context issue, obsolete desktop sidebar color assertion, active-account migration's omission of Storage in its current source, and the obvious HTTPS socket cleanup path. They are either corrected in source or appear addressed, with the verification limitations stated above.

## 7. Stage 3 handoff

Stage 3 remediation has now started on the same development branch.

### Completed source changes in this remediation pass
- Replaced the permissive IPv6 first-hextet check with strict IPv4/IPv6 syntax parsing.
- Limited IPv6 acceptance to global-unicast space and blocked special-purpose ranges including 2001::/23, 2001:db8::/32, 2002::/16, and 3fff::/20.
- Applied the embedded IPv4 address policy to IPv4-mapped IPv6 addresses.
- Expanded the pinned HTTPS regression test vectors for malformed addresses, special-purpose IPv6, mapped private IPv4, and mixed public/private DNS answers.
- These are source changes only. No Deno test, build, or runtime request was executed; no live DNS/provider behavior is certified by this commit.

### Additional Stage 3 remediation updates
- Refined the IPv6 classifier against the IANA IPv6 Special-Purpose Address Registry: the broad non-global `2001::/23` range is denied while the specifically globally reachable service/anycast allocations are handled separately. Documentation, benchmarking, deprecated transition, 6to4, and `3fff::/20` ranges remain blocked. See the [IANA registry](https://www.iana.org/assignments/iana-ipv6-special-registry).
- Replaced the profile test's tautological string assertion with a widget-level test that supplies profile data through the Riverpod provider and verifies the rendered identity/role/department fields.
- Extracted the actual profile password-length rule into `isValidProfilePassword` so both the form and tests use the same implementation.
- Corrected the profile widget assertions to account for labels rendered in both the hero and detail card.
- These tests are authored but still not executed, per the current no-test-run boundary.

### Still open after this pass
- Add deterministic tests for redirect revalidation and timeout/socket cleanup; current live external-request test remains non-deterministic.
- Add a focused test proving profile reads/mutations are scoped to the authenticated Supabase user ID; the new widget test covers rendering, not the underlying identity filter or RPC authorization.
- Continue the prioritized register in dependency order; do not infer Production state from branch source.


Stage 3 should work from this prioritized register, not start unrelated feature development. First address the P1 security classifier and test design; then process data-integrity and operational findings in dependency order. Add tests to the repository but do not run them against Production. Do not merge, deploy, push to `main`, mutate Production, change Social credentials, or create backups as part of this handoff.


### Stage 3 progress — redirect revalidation (2026-12-22)
- Added shared helper `supabase/functions/_shared/https_redirect.ts`. It resolves relative redirect locations and requires the caller's full target validator to run again before the caller uses the returned URL and DNS addresses.
- Refactored `test-api-integration` to use the helper with same-origin enforcement. Cross-origin redirects are rejected before the target validator is invoked, preserving the integration credential boundary.
- Refactored `check-infrastructure` to use the same helper while retaining its existing cross-origin redirect policy; every new host is passed through the monitor's full HTTPS/DNS validation before another pinned request.
- Added deterministic tests for relative URL resolution, same-origin rejection before DNS validation, propagation of unsafe fresh-DNS results, and empty redirect locations.
- These tests are authored, not executed. The existing `example.com` network test in `pinned_https_test.ts` remains non-deterministic and is still a cleanup item.
- The profile identity path was cross-checked against the Supabase username-auth migration: the legacy `app_users.firebase_uid` column stores the Supabase Auth UUID (`auth.uid())), so querying it with `client.auth.currentUser.id` is consistent with the documented schema. The self-name RPC derives the caller identity server-side and limits updates to the caller's active row; authenticated direct table mutation is revoked by the later hardening migration. This is source-level confirmation only, not a live database verification.
- Timeout/socket cleanup still lacks a deterministic transport-level regression test. It remains open; no test or build was run.


### Stage 3 progress — deterministic pinned-connection cleanup (2026-12-22)
- Extracted the final TLS/TCP close policy into `closePinnedConnection` and used it in the request's `finally` path. It closes the TLS handle when TLS exists, otherwise closes the raw TCP handle, and tolerates a socket already closed by the timeout callback.
- Added deterministic tests for established TLS cleanup, pre-TLS TCP cleanup, and idempotent handling of an already-closed TLS socket.
- Removed the external `example.com` DNS/HTTPS test from the pinned transport suite. The remaining tests do not need an external host or live network.
- These tests are authored but were not executed. The helper tests verify the cleanup decision and close behavior; they do not replace a full runtime test of Deno's socket timeout behavior.


### Stage 3 progress — draft invoice item/header consistency (2026-12-22)
- Source review found a data-integrity gap: line-item mutation was restricted to draft invoices, but the database did not automatically reconcile the invoice header subtotal/total after an allowed draft line-item insert, update, or delete. Deleting the final line item was also not explicitly prohibited by that guard.
- Added migration `20261222120000_reconcile_draft_invoice_totals_on_item_mutation.sql`. Its AFTER trigger recomputes the draft invoice subtotal and total from line items, retains discount/tax, rejects a discount larger than the revised subtotal, and rejects an empty invoice. It relies on the existing BEFORE item guard to lock the parent and reject non-draft or payment-bearing invoice edits.
- Added static regression coverage in `supabase/tests/draft_invoice_item_totals_regression.sql` to assert the enabled trigger and its required invariants.
- The mixed public/private DNS test now uses the reserved `.test` hostname; the test rejects the mixed address set before any socket or DNS operation. No public-host network test remains.
- No SQL was applied to Production and no SQL test was executed. The new migration and SQL regression file are source artifacts only; concurrency behavior and trigger interaction still require an approved isolated database test before any release.


## Stage 3 remediation — durable automation queue

**Finding:** the active automation trigger called `process_codex_automation_event` synchronously. That function inserted notifications/tasks and wrote run outcomes in the same transaction as the source client/project/task/payment/contract event. A later migration had briefly introduced a queue, but the following migration removed its enqueue triggers and restored synchronous execution. The retired Edge Function returned HTTP 410 and was not a worker.

**Change authored:** `supabase/migrations/20261222150000_move_automation_to_durable_queue.sql`
- Replaces synchronous action execution in source triggers with enqueue-only event capture.
- Adds a unique per-rule event key, immutable action snapshot, creator snapshot, attempt counter, and next-attempt timestamp.
- Uses a private SECURITY DEFINER queue worker with fixed search path and `FOR UPDATE SKIP LOCKED`.
- Schedules the worker every minute through the existing pg_cron facility.
- Executes internal notification/task actions separately from the source business transaction.
- Keeps action writes and succeeded state atomic; failed action blocks roll back their partial writes.
- Retries up to five times with exponential delay, then records terminal failure.
- Marks pre-existing queued rows without immutable action snapshots as skipped rather than executing against potentially edited rules.

**Validation artifact:** `supabase/tests/automation_queue_regression.sql` checks required columns/indexes, enqueue-only trigger behavior, worker locking/retry logic, scheduler registration, and execution-grant isolation. It was authored but not executed.

**Documentation:** `PHASE49_AUTOMATION_ENGINE.md` now describes asynchronous queue states and delivery/retry semantics.

**Release caveat:** this is source-level implementation only. The migration has NOT been applied to Production, cron has NOT been scheduled in the live database, and no SQL/test/build/deploy/merge action was performed. The automation UI currently shows queued/running states in history but has not yet been updated with clearer asynchronous status guidance or manual retry controls.

**UI follow-up:** the automation run history now labels queued/running/succeeded/failed/skipped/awaiting-approval states in Arabic and uses distinct queue/success/failure icons. This is source-only and has not been runtime-verified.


### Stage 3 source remediation — AI sales pipeline accuracy (2026-12-25)

- Source review found that \`sales.pipeline.summary\` returned a value named \`open_pipeline_by_currency\` while including terminal \`won\` and \`lost\` opportunities. This overstated open pipeline exposure and could mislead management reporting.
- The tool input schema now accepts only non-terminal stages (\`lead\`, \`qualified\`, \`proposal\`, \`negotiation\`). The runtime also applies a server-side exclusion for \`won\` and \`lost\`, so the result remains an open-pipeline summary even if a caller bypasses input validation.
- Added a regression test for accepted open stages, rejected terminal stages, and unknown fields.
- Source-only change on the isolated development branch. No tests, analyzer, build, database operation, Edge Function deployment, merge, or production release was run.


### Stage 3 security correction — exact IPv6 IANA exception matching (2026-12-25)

- A second-pass review against the IANA IPv6 Special-Purpose Address Registry found that the three globally reachable anycast exceptions inside \`2001::/23\` were matched without checking the seventh hextet. This accepted additional addresses outside the exact assigned \`2001:1::1/128\`, \`2001:1::2/128\`, and \`2001:1::3/128\` exceptions.
- The IPv6 classifier now requires the omitted hextet to be zero, matching the exact /128 allocations. Added a negative regression vector for a previously over-broad match and explicit positive vectors for all three assigned anycast addresses.
- Source-only on the development branch. Tests were authored but not executed; no Edge Function deployment or Production change was made.
- Registry reference: https://www.iana.org/assignments/iana-ipv6-special-registry (last updated 2025-10-09).


### 2026-12-25 follow-up hardening

- The open-pipeline summary now excludes terminal opportunities and validates stage values.
- The pinned HTTPS IPv6 exception matcher now accepts only the exact IANA anycast addresses in the special-purpose block.
- The AI operations dashboard caps each paged dataset at 5,000 records, probes one additional row, and shows an accurate partial-data warning when capped. The previous implementation could page without a bound while always reporting that results were complete.
- Production remains unconfigured for AI Agents: read-only inventory found zero Agent profiles, tools, runs, and pending approvals. The new run-rate-limit and memory-cleanup migrations remain source-only.
- These are source/catalog findings; no tests or deployments were run.
