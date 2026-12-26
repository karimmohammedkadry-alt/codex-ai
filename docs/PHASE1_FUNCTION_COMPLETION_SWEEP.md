# CODEX Phase 1 — Functional Completion Sweep

**Date:** 2026-12-25  
**Branch:** `codex/phase1-core-redesign-ai-foundation`  
**Scope:** Complete the remaining core workflows and close functional gaps without merging or deploying to Production.

## Implemented in this sweep

### Project planning and finance
- Gantt task start/due date editing with the same task-management and ownership checks used by database RLS.
- Dependency-aware estimated critical path for Finish-to-Start, Start-to-Start, Finish-to-Finish, and Start-to-Finish dependencies, including lag.
- Protected project schedule baseline capture. Baseline dates are stored separately from live dates, direct client changes are blocked, and replacing a baseline requires explicit confirmation.
- Operational expenses can optionally reference a project. Project financial summaries aggregate linked expenses by currency and keep manual unitemized actual cost separate to avoid silent double counting or currency conversion.

### Knowledge Base
- Article lifecycle: draft → pending review → published or rejected back to draft.
- Review actor, submission time, review time, and rejection comment are recorded.
- Submitter cannot approve their own article.
- Direct client status transitions are blocked; transitions use protected RPCs.
- Editing a published or pending-review article returns it to draft so modified content must be reviewed again.
- Knowledge article review appears in the unified approval inbox.

### Approvals and automation
- Unified approval inbox for attendance closeouts, employee target updates, payment reversals, AI Agent run approvals, and Knowledge reviews.
- Review actions call the original protected RPCs or guarded update path; rejection comments and confirmation dialogs are used where appropriate.
- Automation rules can be edited in addition to being activated/deactivated. Explicit notification recipients are preserved and can be edited.

### AI Agent console
- Failed runs can be replanned only when no execution attempt or recorded tool execution exists.
- Runs with possible tool side effects are not offered a blind retry, reducing duplicate-action risk.
- Duplicate re-planning is blocked within the current console session.
- Cost is shown as unavailable when no reliable cost record exists; the UI does not represent missing provider cost as zero.

## Production database changes applied
- `20261225182103_link_operational_expenses_to_projects`
- `20261225182638_knowledge_article_review_lifecycle`
- `20261225182656_harden_knowledge_review_state_transitions`
- `20261225182808_project_schedule_baseline_snapshots`

All four changes are additive or workflow-guarding schema changes. No business rows were inserted.

## Verification snapshot
- Branch migrations and Production ledger: **263/263 exact version-and-name matches**.
- Public base tables with RLS: **89/89**.
- Critical-severity Supabase issues: **0** at last check.
- New SECURITY DEFINER RPCs use an explicit empty search path; anonymous execution is revoked.
- No Production sample projects, tasks, expenses, Knowledge articles, or test employees were created.
- Catalog-only SQL regression scripts were added for project expense attribution, Knowledge review, and schedule baseline security. They were not run against a separate test environment.

## Outstanding dependencies and acceptance

These items are not claimed as complete:

1. **Provider-side social publishing:** requires supported platform API credentials, OAuth scopes, and account authorization. CODEX currently records publication evidence; it does not claim to publish externally.
2. **Backup and recovery:** requires an approved external backup destination and credentials, plus a restore drill. Customer data is not copied to GitHub.
3. **Cross-module offline support:** encrypted task-status outbox exists; cross-module offline read cache and OS-level background sync remain incomplete.
4. **AI provider cost accuracy:** token usage is recorded, but exact provider billing cost requires a verified pricing/billing source and model configuration.
5. **Knowledge attachment acceptance:** real binary upload/download still needs an authorized-account acceptance; no sample file was placed in Production.
6. **Manual acceptance:** browser/visual, physical-device, and authorized role-workflow acceptance remain outstanding. No test environment or synthetic Production records were created.

## Controls
- PR remains Draft/open/unmerged.
- No Vercel Production deployment or promotion.
- No paid-plan upgrade.
- No test environment or synthetic Production data.
- Leave Management and electronic signatures remain excluded.
