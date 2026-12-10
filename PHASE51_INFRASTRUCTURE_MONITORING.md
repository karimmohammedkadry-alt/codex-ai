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
