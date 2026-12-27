create or replace function public.claim_codex_ai_automation_request(p_request_id uuid)
returns table(
  id uuid,
  agent_id uuid,
  trigger_event text,
  event_payload jsonb,
  attempt_count integer
)
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid text;
  v_can_manage boolean;
begin
  v_uid := private.current_firebase_uid();
  if v_uid is null
     or not public.has_codex_permission('ai.view')
     or not exists (
       select 1
         from public.app_users u
        where u.firebase_uid = v_uid
          and u.is_active = true
     ) then
    raise exception 'AI view permission and an active employee session are required'
      using errcode = '42501';
  end if;

  v_can_manage := public.has_codex_permission('ai.manage');

  update public.codex_ai_automation_requests r
     set status = 'failed',
         error_message = 'Request exhausted its retry lease.',
         completed_at = pg_catalog.now(),
         lease_expires_at = null,
         updated_at = pg_catalog.now()
   where r.status = 'processing'
     and r.lease_expires_at < pg_catalog.now()
     and r.attempt_count >= 3
     and (v_can_manage or r.requested_by_uid = v_uid);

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
     and (
       v_can_manage
       or r.requested_by_uid = v_uid
     )
     and (
       r.status in ('pending', 'failed')
       or (r.status = 'processing' and r.lease_expires_at < pg_catalog.now())
     )
  returning r.id, r.agent_id, r.trigger_event, r.event_payload, r.attempt_count;
end;
$function$;
