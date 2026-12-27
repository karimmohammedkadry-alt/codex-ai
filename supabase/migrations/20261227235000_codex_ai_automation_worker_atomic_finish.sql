-- Atomically finalize an AI automation request and its Agent audit run.
-- This is service-role-only and never executes business tools.
create or replace function codex_private.finish_codex_ai_automation_request(
  p_request_id uuid,
  p_attempt_count integer,
  p_worker_id text,
  p_request_status text,
  p_agent_run_id uuid,
  p_result_summary text default null,
  p_error_message text default null,
  p_model_provider text default null,
  p_model_name text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_role text;
  v_finished_at timestamptz := pg_catalog.now();
  v_updated_id uuid;
begin
  v_role := pg_catalog.current_setting('request.jwt.claim.role', true);
  if v_role is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;

  if p_request_id is null
     or p_attempt_count is null or p_attempt_count < 1 or p_attempt_count > 3
     or p_worker_id is distinct from 'codex-ai-automation-worker'
     or p_request_status is null
     or p_request_status not in ('completed', 'failed')
     or (p_request_status = 'completed' and (p_result_summary is null or p_agent_run_id is null))
     or (p_request_status = 'failed' and nullif(pg_catalog.btrim(p_error_message), '') is null) then
    raise exception 'Invalid AI automation finalization parameters' using errcode = '22023';
  end if;

  update public.codex_ai_automation_requests r
     set status = p_request_status,
         agent_run_id = coalesce(p_agent_run_id, r.agent_run_id),
         result_summary = case when p_request_status = 'completed' then left(p_result_summary, 4000) else null end,
         error_message = case when p_request_status = 'failed' then left(p_error_message, 900) else null end,
         completed_at = case
           when p_request_status = 'completed' or p_attempt_count >= 3 then v_finished_at
           else null
         end,
         lease_expires_at = null,
         updated_at = v_finished_at
   where r.id = p_request_id
     and r.status = 'processing'
     and r.claimed_by_uid = p_worker_id
     and r.attempt_count = p_attempt_count
  returning r.id into v_updated_id;

  if v_updated_id is null then
    return false;
  end if;

  if p_agent_run_id is not null then
    update public.codex_ai_agent_runs ar
       set status = case when p_request_status = 'completed' then 'succeeded' else 'failed' end,
           output_summary = case when p_request_status = 'completed' then left(p_result_summary, 4000) else ar.output_summary end,
           error_message = case when p_request_status = 'failed' then left(p_error_message, 900) else null end,
           model_provider = coalesce(p_model_provider, ar.model_provider),
           model_name = coalesce(p_model_name, ar.model_name),
           finished_at = v_finished_at,
           heartbeat_at = v_finished_at,
           worker_lease_expires_at = null
     where ar.id = p_agent_run_id
       and ar.agent_id = (select r.agent_id from public.codex_ai_automation_requests r where r.id = p_request_id);

    if not found then
      raise exception 'Agent audit run not found for this automation request' using errcode = '23503';
    end if;
  end if;

  return true;
end;
$function$;

revoke all on function codex_private.finish_codex_ai_automation_request(uuid, integer, text, text, uuid, text, text, text, text)
  from public, anon, authenticated;
grant execute on function codex_private.finish_codex_ai_automation_request(uuid, integer, text, text, uuid, text, text, text, text)
  to service_role;
