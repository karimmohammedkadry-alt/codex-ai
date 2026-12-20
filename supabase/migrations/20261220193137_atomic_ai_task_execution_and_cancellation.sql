-- Make the only currently mutating AI Agent tool (tasks.create) atomic
-- with its run-state lock. Cancellation updates the same run row, so whichever
-- transaction acquires the lock first defines the ordering: a confirmed
-- cancellation prevents the task insert; an already-started atomic insert
-- completes before cancellation can be confirmed.

create or replace function public.execute_codex_ai_agent_task_create(
  p_run_id uuid,
  p_tool_call_id uuid,
  p_input jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_run public.codex_ai_agent_runs%rowtype;
  v_agent public.codex_ai_agents%rowtype;
  v_call public.codex_ai_agent_tool_calls%rowtype;
  v_tool public.codex_ai_agent_tools%rowtype;
  v_planned_at timestamptz;
  v_requires_approval boolean;
  v_title text;
  v_priority text;
  v_task_id uuid;
  v_output jsonb;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.view')
     or not private.has_codex_permission('tasks.manage') then
    raise exception 'Insufficient permissions to execute the AI task tool'
      using errcode = '42501';
  end if;

  if p_run_id is null or p_tool_call_id is null
     or p_input is null
     or pg_catalog.jsonb_typeof(p_input) <> 'object' then
    raise exception 'Invalid AI task execution request'
      using errcode = '22023';
  end if;

  -- This row lock is shared with cancelRun's UPDATE of the same run row.
  select * into v_run
    from public.codex_ai_agent_runs
   where id = p_run_id
   for update;

  if not found or v_run.status <> 'running' then
    raise exception 'AI Agent run is no longer running; task creation denied'
      using errcode = '55000';
  end if;

  if v_run.requested_by_uid <> v_uid
     and not private.has_codex_permission('ai.manage') then
    raise exception 'Only the run owner or an AI manager may execute this task'
      using errcode = '42501';
  end if;

  select * into v_agent
    from public.codex_ai_agents
   where id = v_run.agent_id
     and enabled = true
   for share;

  if not found then
    raise exception 'AI Agent is disabled or unavailable'
      using errcode = '55000';
  end if;

  select * into v_call
    from public.codex_ai_agent_tool_calls
   where id = p_tool_call_id
     and run_id = p_run_id
   for update;

  if not found then
    raise exception 'AI Agent tool call not found'
      using errcode = 'P0002';
  end if;

  -- A retry after a committed task creation returns the stored result instead
  -- of creating a second task.
  if v_call.status = 'succeeded' and v_call.output_summary is not null then
    return v_call.output_summary::jsonb;
  end if;

  if v_call.status not in ('proposed','approved')
     or v_call.tool_key <> 'tasks.create'
     or v_call.permission_key <> 'tasks.manage'
     or v_call.requested_by_uid <> v_run.requested_by_uid then
    raise exception 'AI task call is not in an executable state'
      using errcode = '55000';
  end if;

  if p_input is distinct from v_call.input_payload then
    raise exception 'Task input does not match the finalized proposal'
      using errcode = '42501';
  end if;

  select * into v_tool
    from public.codex_ai_agent_tools
   where id = v_call.agent_tool_id
     and agent_id = v_run.agent_id
     and tool_key = 'tasks.create'
     and permission_key = 'tasks.manage'
     and enabled = true
   for share;

  if not found then
    raise exception 'AI task tool is no longer enabled; execution denied'
      using errcode = '42501';
  end if;

  if pg_catalog.jsonb_typeof(v_run.tool_trace) <> 'object'
     or v_run.tool_trace->>'plan_ready' <> 'true'
     or pg_catalog.jsonb_typeof(v_run.tool_trace->'calls') <> 'array' then
    raise exception 'AI Agent plan is not finalized'
      using errcode = '55000';
  end if;

  v_planned_at := nullif(v_run.tool_trace->>'planned_at','')::timestamptz;

  if v_planned_at is null or not exists (
    select 1
      from pg_catalog.jsonb_array_elements(v_run.tool_trace->'calls') as trace(call_data)
     where trace.call_data->>'tool_call_id' = p_tool_call_id::text
       and trace.call_data->>'tool_key' = 'tasks.create'
  ) then
    raise exception 'AI task call is not part of the finalized plan'
      using errcode = '55000';
  end if;

  v_requires_approval :=
    v_run.approval_required
    or v_agent.requires_approval_by_default
    or v_call.approval_required
    or v_tool.approval_required
    or v_tool.risk_level in ('high','critical');

  if v_requires_approval
     and (
       v_run.approved_by_uid is null
       or v_run.approved_at is null
       or v_run.approved_at < v_planned_at
     ) then
    raise exception 'A valid human approval for the finalized plan is required'
      using errcode = '42501';
  end if;

  v_title := pg_catalog.btrim(coalesce(p_input->>'title',''));
  if pg_catalog.length(v_title) < 2 or pg_catalog.length(v_title) > 180 then
    raise exception 'Task title must contain 2–180 characters'
      using errcode = '22023';
  end if;

  v_priority := coalesce(p_input->>'priority','medium');
  if v_priority not in ('low','medium','high','urgent') then
    raise exception 'Invalid task priority'
      using errcode = '22023';
  end if;

  update public.codex_ai_agent_tool_calls
     set status = 'running',
         started_at = pg_catalog.now(),
         approved_by_uid = case when v_requires_approval then v_run.approved_by_uid else null end,
         approved_at = case when v_requires_approval then v_run.approved_at else null end
   where id = p_tool_call_id;

  insert into public.tasks (
    title, description, status, priority,
    assigned_to_uid, created_by_uid, due_at
  )
  values (
    pg_catalog.left(v_title,180),
    pg_catalog.left(coalesce(p_input->>'description',''),1000),
    'todo',
    v_priority,
    v_run.requested_by_uid,
    v_uid,
    nullif(p_input->>'due_at','')::timestamptz
  )
  returning id into v_task_id;

  v_output := pg_catalog.jsonb_build_object(
    'task_id', v_task_id,
    'title', v_title,
    'status', 'todo'
  );

  update public.codex_ai_agent_tool_calls
     set status = 'succeeded',
         output_summary = v_output::text,
         finished_at = pg_catalog.now(),
         error_message = null
   where id = p_tool_call_id;

  return v_output;
end;
$function$;

revoke all on function public.execute_codex_ai_agent_task_create(uuid,uuid,jsonb)
  from public, anon;
grant execute on function public.execute_codex_ai_agent_task_create(uuid,uuid,jsonb)
  to authenticated;
