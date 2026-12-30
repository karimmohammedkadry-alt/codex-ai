-- Atomic, approval-gated reassignment of one uniquely matched open task.
-- Owners and Managers may reassign across the managed team.
-- Branch-only: do not apply to Production until approved rollout.

create or replace function public.execute_codex_ai_agent_team_task_reassign(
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
  v_role text := private.current_codex_role_key();
  v_run public.codex_ai_agent_runs%rowtype;
  v_agent public.codex_ai_agents%rowtype;
  v_call public.codex_ai_agent_tool_calls%rowtype;
  v_tool public.codex_ai_agent_tools%rowtype;
  v_task public.tasks%rowtype;
  v_assignee public.app_users%rowtype;
  v_old_assignee_name text;
  v_match_count integer;
  v_planned_at timestamptz;
  v_requires_approval boolean;
  v_output jsonb;
  v_task_title text;
  v_assignee_name text;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.view')
     or not private.has_codex_permission('tasks.manage')
     or not private.has_codex_permission('tasks.manage_team')
     or coalesce(v_role,'') not in ('owner','admin') then
    raise exception 'Only authorized Managers and Owners may reassign team tasks'
      using errcode = '42501';
  end if;

  if p_run_id is null or p_tool_call_id is null
     or p_input is null or pg_catalog.jsonb_typeof(p_input) <> 'object' then
    raise exception 'Invalid task reassignment request'
      using errcode = '22023';
  end if;

  v_task_title := pg_catalog.btrim(coalesce(p_input->>'task_title',''));
  v_assignee_name := pg_catalog.btrim(coalesce(p_input->>'assignee_name',''));
  if pg_catalog.length(v_task_title) < 2 or pg_catalog.length(v_task_title) > 180
     or pg_catalog.length(v_assignee_name) < 2 or pg_catalog.length(v_assignee_name) > 160 then
    raise exception 'Task title or employee name is invalid'
      using errcode = '22023';
  end if;

  select count(*)::integer into v_match_count
    from public.tasks t
   where lower(pg_catalog.btrim(t.title)) = lower(v_task_title);

  if v_match_count <> 1 then
    raise exception 'The task title must match exactly one task. Use a more specific title.'
      using errcode = 'P0002';
  end if;

  select * into v_task
    from public.tasks t
   where lower(pg_catalog.btrim(t.title)) = lower(v_task_title)
   for update;

  if not found or lower(coalesce(v_task.status,'')) in ('done','completed','cancelled') then
    raise exception 'Only an existing open task can be reassigned'
      using errcode = '55000';
  end if;

  select count(*)::integer into v_match_count
    from public.app_users u
   where lower(pg_catalog.btrim(u.full_name)) = lower(v_assignee_name)
     and u.is_active = true
     and u.deleted_at is null
     and u.role = 'member';

  if v_match_count <> 1 then
    raise exception 'The employee name must match exactly one active employee'
      using errcode = 'P0002';
  end if;

  select * into v_assignee
    from public.app_users u
   where lower(pg_catalog.btrim(u.full_name)) = lower(v_assignee_name)
     and u.is_active = true
     and u.deleted_at is null
     and u.role = 'member'
   limit 1;

  if v_task.assigned_to_uid = v_assignee.firebase_uid then
    raise exception 'The task is already assigned to this employee'
      using errcode = '22023';
  end if;

  select * into v_run
    from public.codex_ai_agent_runs
   where id = p_run_id
   for update;

  if not found or v_run.status <> 'running' or v_run.requested_by_uid <> v_uid then
    raise exception 'AI Agent run is not owned by the active requester or is not running'
      using errcode = '55000';
  end if;

  select * into v_agent
    from public.codex_ai_agents
   where id = v_run.agent_id and enabled = true
   for share;

  if not found then
    raise exception 'AI Agent is disabled or unavailable'
      using errcode = '55000';
  end if;

  select * into v_call
    from public.codex_ai_agent_tool_calls
   where id = p_tool_call_id and run_id = p_run_id
   for update;

  if not found then
    raise exception 'AI Agent tool call not found'
      using errcode = 'P0002';
  end if;

  if v_call.status = 'succeeded' and v_call.output_summary is not null then
    return v_call.output_summary::jsonb;
  end if;

  if v_call.status not in ('proposed','approved')
     or v_call.tool_key <> 'tasks.reassign_for_team'
     or v_call.permission_key <> 'tasks.manage_team'
     or v_call.requested_by_uid <> v_run.requested_by_uid
     or p_input is distinct from v_call.input_payload then
    raise exception 'Task reassignment input does not match the finalized proposal'
      using errcode = '42501';
  end if;

  select * into v_tool
    from public.codex_ai_agent_tools
   where id = v_call.agent_tool_id
     and agent_id = v_run.agent_id
     and tool_key = 'tasks.reassign_for_team'
     and permission_key = 'tasks.manage_team'
     and enabled = true
   for share;

  if not found then
    raise exception 'Team task reassignment tool is no longer enabled'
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
       and trace.call_data->>'tool_key' = 'tasks.reassign_for_team'
  ) then
    raise exception 'Task reassignment is not part of the finalized plan'
      using errcode = '55000';
  end if;

  v_requires_approval :=
    v_run.approval_required
    or v_agent.requires_approval_by_default
    or v_call.approval_required
    or v_tool.approval_required
    or v_tool.risk_level in ('high','critical');

  if v_requires_approval and (
    v_run.approved_by_uid is null
    or v_run.approved_at is null
    or v_run.approved_at < v_planned_at
    or v_run.approved_by_uid = v_uid
  ) then
    raise exception 'A different authorized user must approve this task reassignment'
      using errcode = '42501';
  end if;

  select u.full_name into v_old_assignee_name
    from public.app_users u
   where u.firebase_uid = v_task.assigned_to_uid;

  update public.codex_ai_agent_tool_calls
     set status = 'running',
         started_at = pg_catalog.now(),
         approved_by_uid = case when v_requires_approval then v_run.approved_by_uid else null end,
         approved_at = case when v_requires_approval then v_run.approved_at else null end
   where id = p_tool_call_id;

  update public.tasks
     set assigned_to_uid = v_assignee.firebase_uid,
         updated_at = pg_catalog.now()
   where id = v_task.id;

  v_output := pg_catalog.jsonb_build_object(
    'task_title', v_task.title,
    'previous_assignee', v_old_assignee_name,
    'new_assignee', v_assignee.full_name,
    'department', v_assignee.department,
    'status', v_task.status,
    'due_at', v_task.due_at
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

revoke all on function public.execute_codex_ai_agent_team_task_reassign(uuid, uuid, jsonb) from public, anon;
grant execute on function public.execute_codex_ai_agent_team_task_reassign(uuid, uuid, jsonb) to authenticated;

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'tasks.reassign_for_team',
  'tasks.manage_team',
  '{
    "type": "object",
    "additionalProperties": false,
    "required": ["task_title", "assignee_name"],
    "properties": {
      "task_title": { "type": "string", "minLength": 2, "maxLength": 180 },
      "assignee_name": { "type": "string", "minLength": 2, "maxLength": 160 }
    }
  }'::jsonb,
  true,
  true,
  'high'
from public.codex_ai_agents as agent
where agent.agent_key = 'codex_operations_assistant'
on conflict (agent_id, tool_key) do update
set
  permission_key = excluded.permission_key,
  input_schema = excluded.input_schema,
  approval_required = excluded.approval_required,
  enabled = excluded.enabled,
  risk_level = excluded.risk_level;
