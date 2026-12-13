# Phase 60 — Social OAuth and provider sync implementation

## Scope
Facebook Pages, Instagram Professional accounts and TikTok are included in the same implementation. There is no provider-first release sequence.

## Implemented on the working branch
- Secure OAuth initiation for Facebook, Instagram and TikTok.
- One-time OAuth state values are SHA-256 hashed in the database, expire after 10 minutes and are consumed once.
- TikTok OAuth uses PKCE.
- Meta user tokens are exchanged for long-lived user tokens before Page discovery.
- Facebook Page matching supports the linked username, Page name or Page ID.
- Instagram matching requires the linked Professional account to be discoverable through the authorized Meta Page.
- TikTok matching verifies the authorized profile username against the URL-linked handle.
- Provider access/refresh tokens are stored in Supabase Vault through service-role-only RPC functions. No token is returned to Flutter or stored in a client-readable table.
- Added a manual sync worker for all three providers and a service-role scheduler endpoint for daily batch invocation.
- Added daily account snapshots, post snapshots, sync history, retry-on-rate-limit behavior and partial-sync reporting.
- Added date-filtered analytics, account selection, selected-day published posts, per-post counters, a 7-day reach trend and evidence-qualified diagnostics.
- Added a visible distinction between daily period metrics and cumulative point-in-time counters.
- Consolidated duplicate manual account metric entry into the account dashboard.

## Required Supabase Edge Function Secrets
Set these values in the Supabase project before attempting OAuth. Do not commit them to Git or paste access tokens into CODEX.

### Meta
- `META_APP_ID`
- `META_APP_SECRET`
- `META_GRAPH_API_VERSION` — use a currently supported Graph API version enabled for the Meta app.

### TikTok
- `TIKTOK_CLIENT_KEY`
- `TIKTOK_CLIENT_SECRET`

### OAuth redirect URI
Register this exact callback URL in both developer consoles:
`<SUPABASE_URL>/functions/v1/social-oauth-callback`

The callback function is configured for external provider redirects and validates the one-time state before exchanging any authorization code.

## Requested provider permissions
- Facebook Pages: `pages_show_list`, `pages_read_engagement`, `read_insights`.
- Instagram Professional: `pages_show_list`, `pages_read_engagement`, `instagram_basic`, `instagram_manage_insights`.
- TikTok Display API: `user.info.basic`, `user.info.profile`, `user.info.stats`, `video.list`.
- The app must be approved for the relevant products/scopes and the authorizing user must have the required Page/account role. The code does not bypass provider review or account eligibility.

## Provider constraints
- Facebook Page Insights depends on approved permissions and Page eligibility. Current Meta documentation states Page Insights is only available for Pages with at least 100 likes, most metrics update about every 24 hours, and only 90 days can be requested in one `since`/`until` range. Metric availability and deprecations depend on the Graph API version.
- Instagram Insights requires an eligible Professional account and the correct Meta permissions. Each metric is stored only if the authorized API returns it.
- TikTok Display API provides authorized profile information and public video metadata/counters. It does not provide the private reach, retention or watch-time analytics requested from a full creator analytics dashboard. TikTok video counters are stored as cumulative snapshots, never represented as daily new views.
- Missing metrics remain null and are shown as unavailable, not zero.
- The first reliable local daily snapshot starts the CODEX history. Current lifetime totals are never backfilled into earlier days.

## Daily scheduling
The `social-sync-scheduler` Edge Function is implemented and accepts only the Supabase service-role bearer credential. After the migrations and Edge Functions are deployed to a staging project, configure a Supabase Cron job to POST to:

`<SUPABASE_URL>/functions/v1/social-sync-scheduler`

Use the service-role key as a protected Cron secret/header value. Never place it in Flutter, a public setting, a source file or a client-readable table. The scheduler invokes the same per-account sync worker used by the manual “مزامنة الآن” action.

## Required rollout checks
1. Apply migrations to a staging Supabase project only.
2. Deploy `social-oauth-start`, `social-oauth-callback`, `social-sync` and `social-sync-scheduler` to staging.
3. Configure Meta and TikTok developer apps, redirect URLs, scopes and Edge Function Secrets.
4. Complete real authorization tests for all three providers.
5. Verify Vault token isolation, RLS, account matching, expired/revoked tokens, rate limits, partial metrics and retry behavior.
6. Run the daily scheduler and verify idempotent upserts over multiple days.
7. Run Flutter analyze/tests and verify Web/Windows/mobile layouts before production approval.

## Current release boundary
- Code and migrations are committed to the open working branch only.
- No migrations have been applied to production.
- No Edge Functions have been deployed.
- No Meta/TikTok developer app credentials or user social accounts have been connected.
- No production deployment or PR merge has been performed.