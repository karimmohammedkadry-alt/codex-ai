alter table public.infrastructure_monitors
  add column if not exists last_details jsonb not null default '{}'::jsonb;

create index if not exists infrastructure_checks_monitor_checked_idx
  on public.infrastructure_checks(monitor_id, checked_at desc);
