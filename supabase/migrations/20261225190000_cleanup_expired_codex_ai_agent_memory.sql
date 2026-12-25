-- Phase 2: expire Agent memory automatically.
-- The cleanup is server-owned; authenticated clients cannot invoke it directly.
-- Each scheduled invocation removes at most 500 expired rows.

create or replace function private.cleanup_expired_codex_ai_agent_memory()
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_deleted integer := 0;
begin
  delete from public.codex_ai_agent_memory
   where ctid in (
     select ctid
       from public.codex_ai_agent_memory
      where expires_at is not null
        and expires_at <= pg_catalog.clock_timestamp()
      order by expires_at, ctid
      limit 500
      for update skip locked
   );

  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$function$;

revoke all on function private.cleanup_expired_codex_ai_agent_memory()
  from public, anon, authenticated;
grant execute on function private.cleanup_expired_codex_ai_agent_memory()
  to postgres, service_role;

do $schedule$
declare
  v_existing_job bigint;
begin
  select jobid
    into v_existing_job
    from cron.job
   where jobname = 'codex-ai-agent-memory-expiry'
   limit 1;

  if v_existing_job is not null then
    perform cron.unschedule(v_existing_job);
  end if;

  perform cron.schedule(
    'codex-ai-agent-memory-expiry',
    '*/5 * * * *',
    'select private.cleanup_expired_codex_ai_agent_memory();'
  );
end;
$schedule$;
