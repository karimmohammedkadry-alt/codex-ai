# Phase 59 — Social Intelligence: simultaneous provider implementation

## Decision
Facebook, Instagram and TikTok are first-class providers in the same release scope. None is deferred behind another. The Flutter experience and data model are provider-neutral; each provider adapter implements its own authorization, account discovery, post import and supported insights.

## Current branch changes
- Added `20261211006000_phase59_social_intelligence_foundation.sql`.
- Added provider connection metadata for all three providers.
- Added daily account insight snapshots, daily post metric snapshots and sync-run history.
- Added provider identity fields to existing social accounts/posts.
- OAuth tokens are deliberately not stored in any client-readable table. They belong in server-side Supabase Vault / Edge Function configuration.
- Authenticated CODEX users with `social.view` can read connection state and analytics. Writes are reserved for the server-side sync worker using the service role.
- Daily metric values are nullable: an unavailable metric is unknown, not zero.
- Daily snapshots are unique by account/date and post/date so sync can safely upsert.
- Post/account identity is protected by a composite foreign key.

## Provider adapters — build all three together

### Facebook Pages
- Accept a Page URL and resolve the Page only after the account owner authorizes CODEX.
- Use the official Meta OAuth / Graph API flow and request only the permissions approved for the app and the Page.
- Import Page identity, accessible Page posts and supported Page Insights.
- Store the provider's metric availability and capture timestamp. Respect API version, permissions, account eligibility and retention limits.

### Instagram Professional
- Accept an Instagram profile URL; authorization must confirm an eligible Professional account and its supported Meta linkage.
- Use the official Meta OAuth / Instagram Graph API flow.
- Import accessible media and supported account/media insights.
- Do not promise private insights for personal accounts or metrics not returned for the authorized account/API version.

### TikTok
- Accept a TikTok profile URL and identify the profile.
- Use TikTok's official Login Kit / Display API authorization and approved scopes.
- Import authorized profile/video metadata and engagement counters exposed by the approved API.
- Do not promise daily reach, audience demographics, retention or watch-time metrics unless TikTok exposes them to this specific app/account permission set.

## Common connection lifecycle
1. Link only — URL parsed and stored; no private analytics.
2. Authorization required — owner must complete provider OAuth.
3. Connected — server has a valid authorization and sync is allowed.
4. Needs attention — authorization expired/revoked, permission missing, rate limit or provider error.
5. Disconnected — owner revoked/disconnected the account.

Never ask the user to paste a password, access token or refresh token into CODEX. OAuth callbacks must validate state, bind the authorization to the signed-in CODEX user/account, and store credentials server-side only.

## Data and history rules
- A daily chart begins on the first trustworthy snapshot date unless a provider explicitly supplies historical daily data.
- Never backfill old daily points using current lifetime totals.
- Preserve source, capture timestamp and sync-run outcome.
- Retry rate limits with backoff; use idempotent upserts.
- Sanitize provider error messages before saving or displaying them.
- A missing provider metric stays null and is rendered as “غير متاح من المنصة”.
- Keep existing manual account metrics as a clearly labeled fallback, not as if they were provider-synced values.

## User experience acceptance
- Paste a Facebook Page, Instagram profile or TikTok profile URL.
- Show detected platform and what data can/cannot be retrieved before authorization.
- Connect each platform through its official OAuth flow.
- Choose an account and a calendar date or date range.
- Show daily account metrics and posts published on the selected date.
- Show per-post metrics only where the provider returns them.
- Compare with the previous day / rolling average only when enough comparable data exists.
- Show sync status, last successful sync and stale-data warnings.
- Provide evidence-based account diagnosis and specific content recommendations; do not label an account shadowbanned from low reach alone.
- Export daily/weekly reports after the underlying metrics are available.

## Required delivery sequence
1. Finish and review the shared schema migration.
2. Implement secure OAuth start/callback and token storage for all three providers.
3. Implement the three provider adapters behind one server-side interface.
4. Implement initial import, daily scheduled sync, retries and sync history.
5. Wire date selection, daily account chart, selected-day post list and post-level metrics in Flutter.
6. Add diagnosis/recommendation logic with evidence and confidence labels.
7. Add automated tests for authorization state, token isolation, provider parsing, missing metrics, idempotent sync, date filters, RLS and all three platform adapters.
8. Verify on a staging Supabase project and test Owner/Admin/Member permissions before asking for production approval.

## Implementation status update
The shared daily analytics UI, OAuth start/callback functions, Vault-backed token storage, per-provider sync worker and scheduler endpoint were implemented on the working branch in Phase 60. See [PHASE60_SOCIAL_OAUTH_AND_SYNC_IMPLEMENTATION.md](PHASE60_SOCIAL_OAUTH_AND_SYNC_IMPLEMENTATION.md) for exact files, required secrets and rollout checks.

## Not included / approval gates
- No production migration has been applied.
- No Meta/TikTok developer credentials or user social accounts have been connected.
- Edge Functions have not been deployed to staging or production.
- The daily scheduler has not been configured or run.
- OAuth credentials, provider app IDs/secrets and redirect URLs must be configured by the CODEX owner in the provider consoles and Supabase secrets. Never commit them to Git.
- Each provider's app review / permission approval is an external prerequisite; implementation cannot bypass it.
- No production deployment or PR merge has been performed.
