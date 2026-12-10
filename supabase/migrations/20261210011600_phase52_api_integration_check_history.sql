create table if not exists public.api_integration_checks (
 id uuid primary key default gen_random_uuid(),
 integration_id uuid not null references public.api_integrations(id) on delete cascade,
 checked_at timestamptz not null default now(),
 check_mode text not null check(check_mode in ('health','webhook')),
 status text not null check(status in ('connected','error')),
 http_status integer check(http_status is null or (http_status>=100 and http_status<=599)),
 response_ms integer check(response_ms is null or response_ms>=0),
 error_message text,
 details jsonb not null default '{}'::jsonb
);
create index if not exists api_integration_checks_history_idx on public.api_integration_checks(integration_id,checked_at desc);
alter table public.api_integration_checks enable row level security;
revoke all on public.api_integration_checks from anon;
grant select on public.api_integration_checks to authenticated;
drop policy if exists api_integration_checks_read on public.api_integration_checks;
create policy api_integration_checks_read on public.api_integration_checks for select to authenticated
using(public.is_active_codex_user() and public.has_codex_permission('integrations.view')
and exists(select 1 from public.api_integrations i where i.id=api_integration_checks.integration_id));
