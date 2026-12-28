-- Support both legacy and consolidated Supabase JWT claim settings.
-- This keeps the worker fail-closed while supporting the deployed JWT format.
-- Server-only, atomic claim path for the AI automation worker.
-- The worker only creates analysis summaries; it cannot execute business tools.
create or replace function codex_private.claim_next_codex_ai_automation_requests(
  p_limit integer default 10,
  p_worker_id text default 'codex-ai-automation-worker'
)
returns table (
  id uuid,
  agent_id uuid,
  event_key text,
  trigger_event text,
  event_payload jsonb,
  requested_by_uid text,
  attempt_count integer,
  instructions text,
  preferred_provider text
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_role text;
begin
  v_role := coalesce(
    nullif(pg_catalog.current_setting('request.jwt.claim.role', true), ''),
    nullif(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'
  );
  if v_role is distinct from 'service_role' then
    raise exception 'Service role required' using errcode = '42501';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 10
     or p_worker_id is null or p_worker_id <> 'codex-ai-automation-worker' then
    raise exception 'Invalid worker claim parameters' using errcode = '22023';
  end if;

  update public.codex_ai_automation_requests r
     set status = 'failed',
         error_message = 'Worker lease expired after the maximum number of attempts.',
         completed_at = pg_catalog.now(),
         lease_expires_at = null,
         updated_at = pg_catalog.now()
   where r.status = 'processing'
     and r.lease_expires_at < pg_catalog.now()
     and r.attempt_count >= 3;

  return query
  with candidates as (
    select r.id, a.system_instructions, a.model_provider
      from public.codex_ai_automation_requests r
      join public.codex_ai_agents a on a.id = r.agent_id and a.enabled = true
      join public.app_users u on u.firebase_uid = r.requested_by_uid and u.is_active = true and u.deleted_at is null
     where r.attempt_count < 3
       and r.requested_by_uid is not null
       and (
         r.status = 'pending'
         or (r.status = 'processing' and r.lease_expires_at < pg_catalog.now())
         or (r.status = 'failed'
             and r.updated_at <= pg_catalog.now() - (greatest(r.attempt_count, 1) * interval '1 minute'))
       )
       and (
         lower(coalesce(u.role, '')) in ('owner', 'admin')
         or (
           nullif(lower(btrim(a.department_key)), '') is not null
           and lower(btrim(a.department_key)) =
           case lower(btrim(coalesce(u.department, '')))
             when 'media' then 'social'
             else lower(btrim(coalesce(u.department, '')))
           end
         )
       )
     order by r.created_at, r.id
     for update of r skip locked
     limit p_limit
  )
  update public.codex_ai_automation_requests r
     set status = 'processing',
         claimed_by_uid = p_worker_id,
         attempt_count = r.attempt_count + 1,
         lease_expires_at = pg_catalog.now() + interval '10 minutes',
         error_message = null,
         completed_at = null,
         updated_at = pg_catalog.now()
    from candidates c
   where r.id = c.id
  returning r.id, r.agent_id, r.event_key, r.trigger_event, r.event_payload,
            r.requested_by_uid, r.attempt_count, c.system_instructions, c.model_provider;
end;
$function$;

revoke all on function codex_private.claim_next_codex_ai_automation_requests(integer, text) from public, anon, authenticated;
grant execute on function codex_private.claim_next_codex_ai_automation_requests(integer, text) to service_role;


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
  v_role := coalesce(
    nullif(pg_catalog.current_setting('request.jwt.claim.role', true), ''),
    nullif(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'
  );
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
