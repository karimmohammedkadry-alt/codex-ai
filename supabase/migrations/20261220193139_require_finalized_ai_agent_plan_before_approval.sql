-- A pending run is created before the model finishes planning. Never let a
-- reviewer approve that placeholder state through a direct RPC call.
-- The console hides the action until plan_ready, but the database must enforce
-- the same invariant independently of the client.

begin;

create or replace function public.review_codex_ai_agent_run(
  p_run_id uuid,
  p_decision text,
  p_comment text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_run public.codex_ai_agent_runs%rowtype;
  v_approval public.codex_ai_agent_run_approvals%rowtype;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.manage') then
    raise exception 'Insufficient permissions to review AI agent runs'
      using errcode = '42501';
  end if;

  if p_decision is null or p_decision not in ('approved','rejected') then
    raise exception 'Invalid AI agent run decision'
      using errcode = '22023';
  end if;

  select * into v_run
    from public.codex_ai_agent_runs
   where id = p_run_id
   for update;

  if not found or v_run.status <> 'awaiting_approval' then
    raise exception 'AI agent run is not awaiting approval'
      using errcode = 'P0002';
  end if;

  -- Do not trust UI visibility: a direct RPC caller must not approve/reject
  -- until the finalized plan and its integrity snapshot are persisted.
  if pg_catalog.jsonb_typeof(v_run.tool_trace) is distinct from 'object'
     or v_run.tool_trace->>'version' is distinct from '1'
     or v_run.tool_trace->>'plan_ready' is distinct from 'true'
     or pg_catalog.jsonb_typeof(v_run.tool_trace->'calls') is distinct from 'array'
     or nullif(v_run.tool_trace->>'planned_at', '') is null then
    raise exception 'AI agent plan is not finalized; review is not allowed yet'
      using errcode = '55000';
  end if;

  select * into v_approval
    from public.codex_ai_agent_run_approvals
   where run_id = p_run_id
     and decision = 'pending'
   for update;

  if not found then
    raise exception 'Pending AI agent approval record not found'
      using errcode = 'P0002';
  end if;

  update public.codex_ai_agent_run_approvals
     set decision = p_decision,
         reviewed_by_uid = v_uid,
         review_comment = nullif(pg_catalog.btrim(p_comment), ''),
         reviewed_at = pg_catalog.now()
   where id = v_approval.id;

  update public.codex_ai_agent_runs
     set status = case when p_decision = 'approved' then 'queued' else 'cancelled' end,
         approved_by_uid = case when p_decision = 'approved' then v_uid else null end,
         approved_at = case when p_decision = 'approved' then pg_catalog.now() else null end,
         cancelled_at = case when p_decision = 'rejected' then pg_catalog.now() else null end
   where id = p_run_id;
end;
$function$;

commit;
