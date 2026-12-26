-- Add an atomic per-user quota for Agent planning requests.
-- The Edge Function calls this only after validating the caller's Supabase JWT.
-- The quota state is private and cannot be read or changed by client roles.

create table if not exists private.codex_ai_agent_run_rate_limits (
  user_uid text primary key,
  window_started_at timestamptz not null,
  request_count integer not null default 0
    check (request_count >= 0)
);

revoke all on table private.codex_ai_agent_run_rate_limits
  from public, anon, authenticated, service_role;

create or replace function public.consume_codex_ai_agent_run_quota(
  p_user_uid text,
  p_limit integer default 10,
  p_window_seconds integer default 60
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_count integer;
begin
  if p_user_uid is null
     or p_user_uid !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
     or p_limit < 1 or p_limit > 100
     or p_window_seconds < 10 or p_window_seconds > 3600 then
    raise exception 'Invalid Agent quota request'
      using errcode = '22023';
  end if;

  insert into private.codex_ai_agent_run_rate_limits (
    user_uid, window_started_at, request_count
  )
  values (p_user_uid, v_now, 1)
  on conflict (user_uid) do update
     set window_started_at = case
           when private.codex_ai_agent_run_rate_limits.window_started_at
                + pg_catalog.make_interval(secs => p_window_seconds) <= v_now
             then v_now
           else private.codex_ai_agent_run_rate_limits.window_started_at
         end,
         request_count = case
           when private.codex_ai_agent_run_rate_limits.window_started_at
                + pg_catalog.make_interval(secs => p_window_seconds) <= v_now
             then 1
           else private.codex_ai_agent_run_rate_limits.request_count + 1
         end
  returning request_count into v_count;

  return v_count <= p_limit;
end;
$function$;

revoke all on function public.consume_codex_ai_agent_run_quota(text, integer, integer)
  from public, anon, authenticated;
grant execute on function public.consume_codex_ai_agent_run_quota(text, integer, integer)
  to service_role;

comment on function public.consume_codex_ai_agent_run_quota(text, integer, integer)
  is 'Atomic per-user sliding-window quota for authenticated CODEX Agent planning requests; callable only by service_role.';
