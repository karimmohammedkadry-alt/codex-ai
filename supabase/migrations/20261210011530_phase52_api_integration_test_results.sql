alter table public.api_integrations
 add column if not exists last_response_ms integer,
 add column if not exists last_status_code integer,
 add column if not exists last_result_details jsonb not null default '{}'::jsonb;
alter table public.api_integrations drop constraint if exists api_integrations_last_response_ms_check;
alter table public.api_integrations add constraint api_integrations_last_response_ms_check check(last_response_ms is null or last_response_ms>=0);
alter table public.api_integrations drop constraint if exists api_integrations_last_status_code_check;
alter table public.api_integrations add constraint api_integrations_last_status_code_check check(last_status_code is null or (last_status_code>=100 and last_status_code<=599));
create index if not exists api_integrations_provider_idx on public.api_integrations(provider_key,updated_at desc);
