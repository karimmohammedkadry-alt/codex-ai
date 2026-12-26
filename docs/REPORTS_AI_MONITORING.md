# Reports, AI, Notifications, and Monitoring — Stage 6

This document records the source-level review and deployed-function reconciliation for Stage 6.

## Reports and analytics
- The operations report aggregates only the datasets allowed by the signed-in user's effective permissions.
- Owner weekly reports are restricted to active Owner accounts and are downloaded from private Storage after checking the PDF signature.
- Employee target panels use the target-management permissions and database RPCs/policies.
- Weekly report refresh now keeps the last successful report list visible if a refresh is in progress or fails.

## CODEX AI
- The AI assistant loads only datasets allowed by the user's permissions, reports restricted datasets separately, and marks analytics that reach the 5,000-row cap as partial.
- Financial values stay grouped by currency; cash movement is not labelled as accounting profit.
- AI actions remain proposals until the database approval workflow permits execution.
- The AI Agent Console, memory manager, tool registry, approvals, run history, and operations dashboard use dedicated database tables and RPCs.
- AI analytics and the AI operations dashboard now retain their last successful snapshots during refresh instead of replacing the content with a full-page loading state.

## Notifications
- Notification reads and updates are scoped to the authenticated recipient.
- Task due-soon and overdue notices are synchronized without duplicating existing recipient/category/entity records.
- The notification center clears its older-page cache when the authenticated account changes and discards any in-flight older-page response belonging to the previous account.

## Infrastructure monitoring
- The monitoring Edge Function accepts only public HTTPS hostnames, resolves DNS, checks public IP addresses, pins HTTPS requests to validated addresses, and validates redirect destinations.
- It records website/API/database health checks and advisory RDAP / Certificate Transparency details for domains and certificates.
- The infrastructure page now keeps the last successful monitor/check snapshot visible during refresh and coalesces repeated refresh requests.

## Deployed Edge Function reconciliation
The following functions are active in the live `CODEX SYSTEM` Supabase project, and their deployed `index.ts` content matches the repository source on this branch:
- `codex-ai-assistant`
- `check-infrastructure`
- `generate-owner-weekly-pdf`

## Validation limits
- Source review and read-only deployed-function comparisons were performed.
- No AI provider request was sent as a test, so live Gemini response behavior was not exercised.
- Flutter format/analyze, automated tests, app builds, and visual QA remain deferred to Stage 8.
- No manual Vercel deployment was initiated. The branch's automatic Vercel integration checks reported `Deployment rate limited — retry in 24 hours` for `codex-ai` and `codex-system`; no successful deployment was recorded.
- No merge to the default branch was performed.
