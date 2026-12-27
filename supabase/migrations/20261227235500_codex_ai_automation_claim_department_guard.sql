-- Align the interactive claim path with the worker's Agent department boundary.
-- Global Agents are Owner/Admin-only; department Agents are department-scoped.
create or replace function public.claim_codex_ai_automation_request(p_request_id uuid)
returns table (
  id uuid,
  agent_id uuid,
  trigger_event text,
  event_payload jsonb,
  attempt_count integer
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text;
  v_role text;
  v_department text;
  v_can_manage boolean;
  v_privileged boolean;
begin
  v_uid := private.current_firebase_uid();

  select pg_catalog.lower(pg_catalog.coalesce(u.role, '')),
         pg_catalog.lower(pg_catalog.coalesce(u.department, ''))
    into v_role, v_department
    from public.app_users u
   where u.firebase_uid = v_uid
     and u.is_active = true
     and u.deleted_at is null;

  if v_uid is null or not found or not public.has_codex_permission('ai.view') then
    raise exception 'AI view permission and an active employee session are required'
      using errcode = '42501';
  end if;

  v_privileged := v_role in ('owner', 'admin');
  v_can_manage := public.has_codex_permission('ai.manage');

  -- Expire only requests visible to this actor and within their Agent scope.
  update public.codex_ai_automation_requests r
     set status = 'failed',
         error_message = 'Request exhausted its retry lease.',
         completed_at = pg_catalog.now(),
         lease_expires_at = null,
         updated_at = pg_catalog.now()
   where r.status = 'processing'
     and r.lease_expires_at < pg_catalog.now()
     and r.attempt_count >= 3
     and (r.requested_by_uid = v_uid or v_can_manage)
     and exists (
       select 1
         from public.codex_ai_agents a
        where a.id = r.agent_id
          and a.enabled = true
          and (
            v_privileged
            or (
              nullif(pg_catalog.lower(pg_catalog.btrim(a.department_key)), '') is not null
              and pg_catalog.lower(pg_catalog.btrim(a.department_key)) <> 'management'
              and pg_catalog.lower(pg_catalog.btrim(a.department_key)) =
                case v_department when 'media' then 'social' else v_department end
            )
          )
     );

  return query
  update public.codex_ai_automation_requests r
     set status = 'processing',
         claimed_by_uid = v_uid,
         attempt_count = r.attempt_count + 1,
         lease_expires_at = pg_catalog.now() + interval '5 minutes',
         error_message = null,
         completed_at = null,
         updated_at = pg_catalog.now()
   where r.id = p_request_id
     and r.attempt_count < 3
     and (r.requested_by_uid = v_uid or v_can_manage)
     and (
       r.status = 'pending'
       or (r.status = 'failed'
           and r.updated_at <= pg_catalog.now() -
             (pg_catalog.greatest(r.attempt_count, 1) * interval '1 minute'))
       or (r.status = 'processing' and r.lease_expires_at < pg_catalog.now())
     )
     and exists (
       select 1
         from public.codex_ai_agents a
        where a.id = r.agent_id
          and a.enabled = true
          and (
            v_privileged
            or (
              nullif(pg_catalog.lower(pg_catalog.btrim(a.department_key)), '') is not null
              and pg_catalog.lower(pg_catalog.btrim(a.department_key)) <> 'management'
              and pg_catalog.lower(pg_catalog.btrim(a.department_key)) =
                case v_department when 'media' then 'social' else v_department end
            )
          )
     )
  returning r.id, r.agent_id, r.trigger_event, r.event_payload, r.attempt_count;
end;
$function$;

revoke all on function public.claim_codex_ai_automation_request(uuid) from public, anon;
grant execute on function public.claim_codex_ai_automation_request(uuid) to authenticated;
