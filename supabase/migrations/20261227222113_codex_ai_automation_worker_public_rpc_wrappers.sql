-- Stable public RPC names used by the Edge worker; the implementation stays private.
create or replace function public.claim_next_codex_ai_automation_requests(
  p_limit integer default 10,
  p_worker_id text default 'codex-ai-automation-worker'
)
returns table (
  id uuid, agent_id uuid, event_key text, trigger_event text,
  event_payload jsonb, requested_by_uid text, attempt_count integer,
  instructions text, preferred_provider text
)
language sql
set search_path = ''
as $function$
  select * from codex_private.claim_next_codex_ai_automation_requests(p_limit, p_worker_id);
$function$;

create or replace function public.finish_codex_ai_automation_request(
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
language sql
set search_path = ''
as $function$
  select codex_private.finish_codex_ai_automation_request(
    p_request_id, p_attempt_count, p_worker_id, p_request_status,
    p_agent_run_id, p_result_summary, p_error_message, p_model_provider, p_model_name
  );
$function$;

revoke all on function public.claim_next_codex_ai_automation_requests(integer,text)
  from public, anon, authenticated;
revoke all on function public.finish_codex_ai_automation_request(uuid,integer,text,text,uuid,text,text,text,text)
  from public, anon, authenticated;
grant execute on function public.claim_next_codex_ai_automation_requests(integer,text)
  to service_role;
grant execute on function public.finish_codex_ai_automation_request(uuid,integer,text,text,uuid,text,text,text,text)
  to service_role;
