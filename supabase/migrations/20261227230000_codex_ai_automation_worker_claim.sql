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
  v_role := pg_catalog.current_setting('request.jwt.claim.role', true);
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
