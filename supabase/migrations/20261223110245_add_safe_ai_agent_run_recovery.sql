alter table public.codex_ai_agent_runs
  add column if not exists heartbeat_at timestamptz,
  add column if not exists worker_lease_expires_at timestamptz,
  add column if not exists execution_attempt integer not null default 0;

alter table public.codex_ai_agent_runs
  drop constraint if exists codex_ai_agent_runs_execution_attempt_check;

alter table public.codex_ai_agent_runs
  add constraint codex_ai_agent_runs_execution_attempt_check
  check (execution_attempt >= 0);

create index if not exists codex_ai_agent_runs_expired_lease_idx
  on public.codex_ai_agent_runs(worker_lease_expires_at)
  where status = 'running';

create or replace function private.recover_codex_ai_agent_runs()
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_recovered integer := 0;
begin
  with stale_runs as (
    select r.id
      from public.codex_ai_agent_runs r
     where
       (r.status = 'running'
        and coalesce(r.worker_lease_expires_at, r.started_at + interval '10 minutes')
            < pg_catalog.clock_timestamp())
       or
       (r.status = 'queued'
        and r.created_at < pg_catalog.clock_timestamp() - interval '10 minutes')
       or
       (r.status = 'awaiting_approval'
        and coalesce(r.tool_trace->>'plan_ready', 'false') <> 'true'
        and r.created_at < pg_catalog.clock_timestamp() - interval '10 minutes')
     order by r.created_at
     for update skip locked
  ),
  recovered_runs as (
    update public.codex_ai_agent_runs r
       set status = 'failed',
           error_message = case
             when r.status = 'running'
               then 'Execution worker lease expired. The run was stopped without automatic replay to prevent duplicate side effects.'
             else 'Agent planning did not finish within the recovery window. Create a new run and review its plan.'
           end,
           finished_at = pg_catalog.clock_timestamp(),
           heartbeat_at = pg_catalog.clock_timestamp(),
           worker_lease_expires_at = null
      from stale_runs stale
     where r.id = stale.id
       and r.status in ('running', 'queued', 'awaiting_approval')
    returning r.id
  ),
  failed_calls as (
    update public.codex_ai_agent_tool_calls c
       set status = 'failed',
           error_message = 'Parent Agent run was stopped by recovery. No automatic replay was attempted; inspect any side effects before creating a new run.',
           finished_at = pg_catalog.clock_timestamp()
     where c.run_id in (select id from recovered_runs)
       and c.status in ('proposed', 'approved', 'running')
    returning c.id
  )
  select count(*)::integer into v_recovered from recovered_runs;

  return v_recovered;
end;
$function$;

revoke all on function private.recover_codex_ai_agent_runs() from public, anon, authenticated;
grant execute on function private.recover_codex_ai_agent_runs() to postgres, service_role;

do $schedule$
declare
  v_existing_job bigint;
begin
  select jobid into v_existing_job
    from cron.job
   where jobname = 'codex-ai-agent-run-recovery'
   limit 1;
  if v_existing_job is not null then
    perform cron.unschedule(v_existing_job);
  end if;
  perform cron.schedule(
    'codex-ai-agent-run-recovery',
    '*/5 * * * *',
    'select private.recover_codex_ai_agent_runs();'
  );
end;
$schedule$;
