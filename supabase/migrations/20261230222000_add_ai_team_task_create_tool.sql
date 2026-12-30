-- Register and implement approval-gated team task creation.
-- Owners can assign across the company; Managers can assign only within their
-- own department. Tasks are assigned to active member-role employees only.
-- Branch-only: do not apply to Production until rollout approval.

create or replace function public.execute_codex_ai_agent_team_task_create(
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
  v_requester public.app_users%rowtype;
  v_assignee public.app_users%rowtype;
  v_planned_at timestamptz;
  v_requires_approval boolean;
  v_matches integer;
  v_task_id uuid;
  v_title text;
  v_priority text;
  v_due_at text;
  v_output jsonb;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.view')
     or not private.has_codex_permission('tasks.manage')
     or not private.has_codex_permission('tasks.manage_team')
     or coalesce(v_role,'') not in ('owner','admin') then
    raise exception 'Only authorized Managers and Owners may assign AI-created team tasks'
      using errcode = '42501';
  end if;

  if p_run_id is null or p_tool_call_id is null
     or p_input is null or pg_catalog.jsonb_typeof(p_input) <> 'object' then
    raise exception 'Invalid team task creation request'
      using errcode = '22023';
  end if;

  v_title := pg_catalog.btrim(coalesce(p_input->>'title',''));
  v_priority := coalesce(p_input->>'priority','medium');
  v_due_at := nullif(p_input->>'due_at','');

  if pg_catalog.length(v_title) < 2 or pg_catalog.length(v_title) > 180
     or pg_catalog.length(pg_catalog.btrim(coalesce(p_input->>'assignee_name',''))) < 2
     or pg_catalog.length(pg_catalog.btrim(coalesce(p_input->>'assignee_name',''))) > 160
     or pg_catalog.length(coalesce(p_input->>'description','')) > 1000
     or v_priority not in ('low','medium','high','urgent')
     or (v_due_at is not null and
         (v_due_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$')) then
    raise exception 'Team task input contains invalid fields'
      using errcode = '22023';
  end if;

  select * into v_requester
    from public.app_users
   where firebase_uid = v_uid
     and is_active = true
     and deleted_at is null;

  if not found then
    raise exception 'The requesting employee profile is not active'
      using errcode = '42501';
  end if;

  if v_role = 'admin' and nullif(pg_catalog.btrim(coalesce(v_requester.department,'')), '') is null then
    raise exception 'A Manager must have a department set before assigning team tasks'
      using errcode = '42501';
  end if;

  select count(*) into v_matches
    from public.app_users u
   where lower(pg_catalog.btrim(u.full_name)) =
         lower(pg_catalog.btrim(p_input->>'assignee_name'))
     and u.is_active = true
     and u.deleted_at is null
     and u.role = 'member'
     and (
       v_role = 'owner'
       or lower(pg_catalog.btrim(coalesce(u.department,''))) =
          lower(pg_catalog.btrim(coalesce(v_requester.department,'')))
     );

  if v_matches <> 1 then
    raise exception 'The employee name must match exactly one active employee in the allowed assignment scope'
      using errcode = 'P0002';
  end if;

  select * into v_assignee
    from public.app_users u
   where lower(pg_catalog.btrim(u.full_name)) =
         lower(pg_catalog.btrim(p_input->>'assignee_name'))
     and u.is_active = true
     and u.deleted_at is null
     and u.role = 'member'
     and (
       v_role = 'owner'
       or lower(pg_catalog.btrim(coalesce(u.department,''))) =
          lower(pg_catalog.btrim(coalesce(v_requester.department,'')))
     )
   limit 1;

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
     or v_call.tool_key <> 'tasks.create_for_team'
     or v_call.permission_key <> 'tasks.manage_team'
     or v_call.requested_by_uid <> v_run.requested_by_uid
     or p_input is distinct from v_call.input_payload then
    raise exception 'Team task input does not match the finalized proposal'
      using errcode = '42501';
  end if;

  select * into v_tool
    from public.codex_ai_agent_tools
   where id = v_call.agent_tool_id
     and agent_id = v_run.agent_id
     and tool_key = 'tasks.create_for_team'
     and permission_key = 'tasks.manage_team'
     and enabled = true
   for share;

  if not found then
    raise exception 'Team task tool is no longer enabled'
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
       and trace.call_data->>'tool_key' = 'tasks.create_for_team'
  ) then
    raise exception 'Team task call is not part of the finalized plan'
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
    raise exception 'A different authorized user must approve team task assignment'
      using errcode = '42501';
  end if;

  update public.codex_ai_agent_tool_calls
     set status = 'running',
         started_at = pg_catalog.now(),
         approved_by_uid = case when v_requires_approval then v_run.approved_by_uid else null end,
         approved_at = case when v_requires_approval then v_run.approved_at else null end
   where id = p_tool_call_id;

  insert into public.tasks (
    title, description, status, priority, assigned_to_uid, created_by_uid, due_at
  ) values (
    pg_catalog.left(v_title,180),
    pg_catalog.left(coalesce(p_input->>'description',''),1000),
    'todo',
    v_priority,
    v_assignee.firebase_uid,
    v_uid,
    nullif(v_due_at,'')::timestamptz
  )
  returning id into v_task_id;

  v_output := pg_catalog.jsonb_build_object(
    'task_id', v_task_id,
    'title', v_title,
    'assignee_name', v_assignee.full_name,
    'assignee_department', v_assignee.department,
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

revoke all on function public.execute_codex_ai_agent_team_task_create(uuid, uuid, jsonb) from public, anon;
grant execute on function public.execute_codex_ai_agent_team_task_create(uuid, uuid, jsonb) to authenticated;

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'tasks.create_for_team',
  'tasks.manage_team',
  '{
    "type": "object",
    "additionalProperties": false,
    "required": ["assignee_name", "title"],
    "properties": {
      "assignee_name": { "type": "string", "minLength": 2, "maxLength": 160 },
      "title": { "type": "string", "minLength": 2, "maxLength": 180 },
      "description": { "type": "string", "maxLength": 1000 },
      "priority": { "type": "string", "enum": ["low", "medium", "high", "urgent"] },
      "due_at": { "type": "string", "format": "date-time" }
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
