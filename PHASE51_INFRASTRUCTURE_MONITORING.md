# Phase 51 — Infrastructure Monitoring & DevOps

## Existing foundation retained
- Existing infrastructure monitor and check tables.
- Existing scheduled Supabase Cron job `codex-infrastructure-checks` remains active every five minutes.
- The Edge Function continues to validate public HTTPS hosts and block private/reserved IP targets.
- Existing Owner notifications for service down/recovery remain.

## Added
- Persist detailed check metadata in `infrastructure_monitors.last_details`.
- Record resolved public DNS addresses.
- Domain monitors query RDAP for registration expiry when the registry provides it.
- SSL monitors query Certificate Transparency records and surface advisory expiry information.
- Notify Owner when a known domain registration is within 30 days of expiry or a CT certificate record is within 14 days.
- Show DNS, RDAP and CT metadata in the Infrastructure page.
- Added an index for monitor check history.

## Monitor type semantics
- Website/API: HTTPS response check (HEAD, with a small ranged GET fallback for 405).
- Database: HTTPS health-check endpoint only. This is not a direct Postgres connection test; never enter connection strings or credentials.
- Domain: DNS resolution plus RDAP registration expiry where available.
- SSL: HTTPS response plus public Certificate Transparency expiry hints.

## Important limitations
- RDAP may not provide expiry information for every TLD or subdomain.
- Certificate Transparency data is advisory and is not a direct read of the certificate currently served by the web server.
- Database monitors require an externally reachable HTTPS health endpoint; they do not expose database credentials or open raw database ports.
- No new monitors were seeded. The existing production website monitor remains the only configured monitor until real health URLs are supplied.

## Scheduled authentication correction

The scheduled pg_net request sends the dedicated `x-cron-secret` header, not a user JWT. The Supabase API gateway was rejecting it before the function could validate that secret (HTTP 401: `UNAUTHORIZED_NO_AUTH_HEADER`). The function's gateway JWT verification is therefore disabled in `supabase/config.toml`, while the function itself enforces one of two paths:
- Scheduled call: the secret is checked through `verify_codex_infrastructure_cron_secret`.
- Manual call: a valid Supabase user session and `infrastructure.manage` permission are required.

The deployed function was updated to this configuration and the scheduled request was manually replayed successfully: HTTP 200, one monitor checked, production website returned HTTP 200 (`up`). Requests without a valid cron secret or authorized user remain rejected by the function.
