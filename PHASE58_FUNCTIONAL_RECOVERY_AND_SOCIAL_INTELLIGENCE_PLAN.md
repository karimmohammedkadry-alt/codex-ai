# PHASE 58 — Functional Recovery, Product Cleanup & Social Intelligence

Date: 2026-12-11  
Repository: `karimmohammedkadry-alt/codex-ai`  
Branch: `feat/full-audit-remediation-dec-2026`  
Parent audit: `PHASE57_UI_FUNCTIONAL_AUDIT.md`

## Objective

Turn the current source-level audit into a tested, usable business system. Restore only missing or broken behavior, remove low-value duplication and clutter, and replace manual-only social reporting with an official-API-based daily analytics workspace.

No existing working feature should be rewritten just to change its appearance. No production migration, deployment, external account connection, or destructive removal is included in this plan.

## Workstream A — Functional recovery

### A1. Build a page-by-page acceptance matrix

For each routed page, record:
- Route and required role/permission.
- Primary user task and all visible actions.
- Database tables, views, RPCs, Edge Functions, Storage buckets, and external services used.
- Loading, empty, error, offline, and permission-denied behavior.
- Create/read/update/delete behavior where applicable.
- Tests that prove the behavior.

Statuses must distinguish: implemented in source, unit-tested, integration-tested on staging, and verified in production. Never mark a feature working based only on a button or source file.

### A2. Restore and verify high-priority workflows

Priority 0:
1. Authentication, startup, routing, and permission boundaries.
2. Client create/edit/details/assignment and activity history.
3. Tasks, project lifecycle, and notifications.
4. Chat messages, read receipts, and private attachments.
5. Invoices, payments, contracts, and finance calculations.
6. Sales pipeline and activity history.
7. Social account registration and content management.
8. Excel import dry-run, duplicate detection, permission enforcement, and import history.

Priority 1:
9. User management, employee targets, and attendance.
10. Reports and exports.
11. Knowledge base and audit logs.
12. Infrastructure health checks.
13. API integration health checks and secret rotation.
14. Automation rule creation, event triggering, execution logs, retries, and failure handling.
15. AI assistant request, approval, and execution flows.

For each feature, repair only missing wiring, incorrect query/RPC, permissions, validation, state handling, or error handling. Add widget/repository/integration tests alongside the fix.

### A3. Environment and release verification

- Apply pending migrations to a disposable/staging Supabase project first.
- Deploy Edge Functions to staging and configure secrets only through secure environment configuration.
- Run Flutter analyze, unit/widget tests, Web build, and Windows build.
- Execute role-based tests for Owner/Admin/Member, including denied access.
- Test Arabic RTL, English LTR, mobile/tablet/desktop, keyboard navigation, and slow/offline network behavior.
- Only after a green staging acceptance report request approval for production migration/deployment. Production remains untouched until explicit approval.

## Workstream B — Remove clutter without breaking useful workflows

### Keep as core business workflows
- Home dashboard and actionable KPI summary.
- Clients, CRM, sales, tasks, projects, chat, finance, invoices, contracts.
- Users/permissions, attendance, targets.
- Social accounts, content calendar, campaigns where a real campaign is being tracked.
- Reports, audit log, settings, integrations, automation, infrastructure.

### Consolidate or simplify
1. **Social metrics entry:** currently manual metric-entry flows exist in both the Social Hub and account dashboard. Keep one primary entry point in the account dashboard; retain manual entry only as an explicitly labeled fallback when the platform API is unavailable.
2. **Social analytics:** replace the current latest-manual-measurement summary with the daily analytics workspace in Workstream C. Do not show duplicate summary cards in multiple tabs.
3. **Social account status:** show one consistent state: Link only, Authorization required, Connected, Needs attention, or Disconnected. Do not label a profile link as an integration.
4. **Page headers and repeated explanatory cards:** remove redundant descriptions and repeated actions when the same action is already available in the page header.
5. **Low-value empty panels:** hide optional sections when there is no data or permission, while keeping a clear empty-state action if the user can create the first record.
6. **Settings/integrations:** keep configuration in one place; avoid duplicating connection controls on feature pages.

Do not remove an entire module based on visual preference. Before deleting a section, prove it has no unique workflow, data, permission, or report dependency. If it has value, consolidate it instead.

## Workstream C — Social Intelligence (main new capability)

### C1. User experience

In Social Hub > Accounts:
1. User pastes a Facebook Page, Instagram profile, or TikTok profile URL.
2. CODEX validates the URL and detects the platform/handle where possible.
3. Show the detected profile and explain whether public-only data or official analytics access is available.
4. User presses **Connect account** and completes the platform's official OAuth authorization. Never ask for the platform password or ask the user to paste access tokens.
5. After successful authorization, CODEX imports available profile data and posts, then begins daily snapshots.

In the account dashboard:
- Account selector and platform badge.
- Date picker with a single day or custom date range.
- Daily account-performance trend.
- For the selected day: posts published on that day, with a post card and available metrics.
- Post detail: views, reach (when supplied), impressions (when supplied), likes, comments, shares, saves, interactions, engagement rate, and metric capture time.
- Compare selected day with previous day, previous 7-day average, and previous equivalent weekday where enough history exists.
- Account diagnosis: detected issues, evidence, severity, confidence, and recommended corrective actions.
- Content recommendations based on top/bottom posts and the selected date range.
- Export daily/weekly report to PDF/Excel.

### C2. Daily data model

Add a secure, provider-neutral storage model (exact migration names and SQL are part of implementation):
- `social_provider_connections`: account/provider identity, granted scopes, token reference, expiry, connection status, last successful sync, last error. Never store raw access tokens in client-readable tables.
- `social_post_metrics_daily`: account, post, metric date, platform metrics, capture timestamp, source, uniqueness key.
- `social_account_insights_daily`: account, metric date, follower count, reach, impressions/views, profile visits, interactions, follows/unfollows and other platform-supported metrics.
- `social_sync_runs`: start/end, status, records processed, retry count, error code, sanitized error.
- `social_account_issues` or derived diagnosis records: issue code, evidence window, severity, confidence, recommendation, generated timestamp.

Existing `social_accounts`, `social_account_metrics`, and `social_posts` are reused and extended only where needed. Keep manually entered values explicitly marked as manual; never blend them silently with API-sourced data.

### C3. Daily sync behavior

- Initial sync imports the available account profile, recent posts, and current metrics.
- Scheduled sync captures account and post metric snapshots at least once per day.
- Backfill only the historical ranges the provider actually exposes.
- Store the timestamp and source for every snapshot.
- Idempotent upserts prevent duplicate daily records.
- Retry rate limits/transient errors with bounded backoff; mark expired/revoked authorization as Needs attention.
- Use Supabase scheduled functions/cron or an equivalent secure server-side scheduler; never put provider secrets in Flutter.
- Show a clear "last synchronized" timestamp and stale-data warning.

Important: A historical daily chart is only trustworthy from the first day CODEX started collecting snapshots, unless the platform API explicitly returns historical daily values. A post's current lifetime total must not be presented as its historical value on an earlier day.

### C4. Platform feasibility and honest limits

**Facebook Pages / Instagram Professional**
- Integrate Meta Graph API and Insights APIs with Meta OAuth and required permissions.
- Facebook Page insights require the relevant Page access token and ANALYZE task; Meta documents `read_insights` and `pages_read_engagement` requirements. Some Page insights have eligibility/retention/freshness limitations, and metrics can be deprecated between API versions.
- Instagram Insights are for eligible Professional accounts and supported media/account metrics. Account and media metrics vary by content type, permissions, and API version.
- Support Facebook Pages and Instagram Professional accounts first because this is the most useful combined business workflow.

**TikTok**
- Use TikTok Login Kit and Display API scopes such as `user.info.basic` and `video.list` for authorized profile/video information.
- The public Display API can provide profile and video metadata such as views, likes, comments, and shares when authorized and requested. Do not promise all private creator analytics, daily reach, audience retention, or watch-time breakdowns unless the approved API scope/product returns them.
- Add richer TikTok analytics only if CODEX receives the required product access and permissions. Research API is not a substitute for normal business-account OAuth; access is restricted.

**Link-only fallback**
- A pasted URL alone can identify/validate a profile and open it. It cannot reliably reveal private reach, impressions, saves, profile visits, audience data, or historical analytics. Do not scrape login-gated data or bypass platform access controls.
- When official API access is unavailable, show public fields that are actually accessible and allow a clearly labeled manual import/entry. Mark unavailable metrics as unavailable, not zero.

### C5. Per-post analysis and account diagnosis

For each post, analyze only evidence actually available:
- Format, publish date/time, caption length, opening hook, CTA, hashtags, topic, and visual/video content if legally/technically accessible.
- Performance normalized for post age and platform; compare like with like (Reel vs Reel, image vs image).
- Engagement rate formula is platform-specific and must show its denominator (reach, views, or followers); never compare incompatible formulas.
- Flag possible issues such as inconsistent posting, weak opening hook, low shares/saves relative to reach, low profile-action rate, repeated topics, poor format mix, or weak CTA—only when supported by enough observations.
- Do not claim "shadowban" or an algorithm penalty from low reach alone. Show it as unverified and list evidence needed.
- Recommendations must be specific and testable: proposed hook, content angle, CTA, format, posting experiment, and success metric.
- AI-generated recommendations must cite the observed post/metric and be labeled as suggestions, not facts.

## Workstream D — CRAP design acceptance

Apply the existing CODEX theme:
- Contrast: hierarchy, readable metrics, status distinction, focus and error visibility.
- Repetition: shared KPI, chart, post-card, date-filter, issue-card, and empty-state components.
- Alignment: consistent grid, spacing, page width, and RTL/LTR behavior.
- Proximity: group date filters with charts, post metrics with their post, and issues with evidence/recommendations.

No new visual theme or page-specific color palette. Use restrained motion and respect reduced-motion settings.

## Definition of done

A feature is complete only when:
- The actual workflow passes on staging with the required role.
- The data persists and reloads correctly.
- Loading/empty/error/offline states are handled.
- A test covers the success and failure paths.
- Audit logging and RLS/permissions are verified.
- The UI follows CRAP and works in RTL/LTR and responsive sizes.

For Social Intelligence specifically:
- A Facebook Page and Instagram Professional account can complete OAuth and sync.
- A selected date returns the right account snapshot and posts published that day.
- Post-level metrics show source and capture time.
- Missing/unavailable metrics are explicit.
- Daily historical data is not fabricated.
- Diagnosis and recommendations link to evidence.
- Revoked tokens, rate limits, and sync failures are visible and recoverable.

## Approval boundaries

This document is a plan only. No provider OAuth app registration, secret creation, account connection, production migration, data deletion, production deployment, or PR merge is performed by this plan. Existing features are preserved until their dependencies and usage are verified.
