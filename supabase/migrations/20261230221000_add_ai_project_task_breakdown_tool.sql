-- Register and implement approval-gated project task breakdown.
-- Creates tasks only for projects the requester owns or belongs to, assigns them
-- to the requester, and requires approval by a different authorized user.
-- Branch-only: do not apply to Production until rollout approval.

create or replace function public.execute_codex_ai_agent_project_task_breakdown(
  p_run_id uuid,
  p_tool_call_id uuid,
  p_project_id uuid,
  p_project_name text,
  p_tasks jsonb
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
  v_project public.projects%rowtype;
  v_planned_at timestamptz;
  v_requires_approval boolean;
  v_item record;
  v_task_id uuid;
  v_created jsonb := '[]'::jsonb;
  v_output jsonb;
  v_count integer := 0;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.view')
     or not private.has_codex_permission('tasks.manage')
     or not private.has_codex_permission('projects.view') then
    raise exception 'Insufficient permissions to create a project task breakdown'
      using errcode = '42501';
  end if;

  if p_run_id is null or p_tool_call_id is null or p_project_id is null
     or nullif(pg_catalog.btrim(p_project_name), '') is null
     or p_tasks is null or pg_catalog.jsonb_typeof(p_tasks) <> 'array'
     or pg_catalog.jsonb_array_length(p_tasks) < 1
     or pg_catalog.jsonb_array_length(p_tasks) > 20 then
    raise exception 'A project and between 1 and 20 proposed tasks are required'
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
     or v_call.tool_key <> 'project.task_breakdown'
     or v_call.permission_key <> 'tasks.manage'
     or v_call.requested_by_uid <> v_run.requested_by_uid
     or p_project_name is distinct from v_call.input_payload->>'project_name'
     or p_tasks is distinct from v_call.input_payload->'tasks' then
    raise exception 'Project task breakdown does not match the finalized proposal'
      using errcode = '42501';
  end if;

  select * into v_tool
    from public.codex_ai_agent_tools
   where id = v_call.agent_tool_id
     and agent_id = v_run.agent_id
     and tool_key = 'project.task_breakdown'
     and permission_key = 'tasks.manage'
     and enabled = true
   for share;

  if not found then
    raise exception 'Project task breakdown tool is no longer enabled'
      using errcode = '42501';
  end if;

  select * into v_project
    from public.projects
   where id = p_project_id
   for share;

  if not found or v_project.name is distinct from p_project_name
     or v_project.status in ('completed','cancelled') then
    raise exception 'The selected project is unavailable or no longer accepts new tasks'
      using errcode = '23503';
  end if;

  if not private.has_codex_permission('projects.manage')
     and v_project.owner_uid <> v_uid
     and not exists (
       select 1 from public.project_members pm
        where pm.project_id = v_project.id and pm.employee_uid = v_uid
     ) then
    raise exception 'The requester is not a member of the selected project'
      using errcode = '42501';
  end if;

  if exists (
    select 1
      from pg_catalog.jsonb_to_recordset(p_tasks)
        as t(title text, description text, priority text, due_at text)
     where nullif(pg_catalog.btrim(t.title), '') is null
        or pg_catalog.length(pg_catalog.btrim(t.title)) < 2
        or pg_catalog.length(pg_catalog.btrim(t.title)) > 180
        or pg_catalog.length(coalesce(t.description, '')) > 1000
        or coalesce(t.priority, 'medium') not in ('low','medium','high','urgent')
        or (nullif(t.due_at, '') is not null and
            t.due_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})
  ) then
    raise exception 'One or more proposed tasks contain invalid fields'
      using errcode = '22023';
  end if;

  if pg_catalog.jsonb_typeof(v_run.tool_trace) <> 'object'
     or v_run.tool_trace->>'plan_ready' <> 'true'
     or pg_catalog.jsonb_typeof(v_run.tool_trace->'calls') <> 'array' then
    raise exception 'AI Agent plan is not finalized'
      using errcode = '55000';
  end if;

  v_planned_at := nullif(v_run.tool_trace->>'planned_at', '')::timestamptz;
  if v_planned_at is null or not exists (
    select 1
      from pg_catalog.jsonb_array_elements(v_run.tool_trace->'calls') as trace(call_data)
     where trace.call_data->>'tool_call_id' = p_tool_call_id::text
       and trace.call_data->>'tool_key' = 'project.task_breakdown'
  ) then
    raise exception 'Project task breakdown is not part of the finalized plan'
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
    raise exception 'A different authorized user must approve this finalized project task breakdown'
      using errcode = '42501';
  end if;

  update public.codex_ai_agent_tool_calls
     set status = 'running',
         started_at = pg_catalog.now(),
         approved_by_uid = case when v_requires_approval then v_run.approved_by_uid else null end,
         approved_at = case when v_requires_approval then v_run.approved_at else null end
   where id = p_tool_call_id;

  for v_item in
    select * from pg_catalog.jsonb_to_recordset(p_tasks)
      as t(title text, description text, priority text, due_at text)
  loop
    insert into public.tasks (
      title, description, status, priority, assigned_to_uid,
      created_by_uid, project_id, due_at
    ) values (
      pg_catalog.left(pg_catalog.btrim(v_item.title), 180),
      pg_catalog.left(coalesce(v_item.description, ''), 1000),
      'todo',
      coalesce(v_item.priority, 'medium'),
      v_uid,
      v_uid,
      v_project.id,
      nullif(v_item.due_at, '')::timestamptz
    )
    returning id into v_task_id;

    v_created := v_created || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'task_id', v_task_id,
        'title', pg_catalog.btrim(v_item.title),
        'status', 'todo',
        'priority', coalesce(v_item.priority, 'medium')
      )
    );
    v_count := v_count + 1;
  end loop;

  v_output := pg_catalog.jsonb_build_object(
    'project_id', v_project.id,
    'project_name', v_project.name,
    'created_count', v_count,
    'tasks', v_created,
    'assigned_to', 'requester',
    'status', 'succeeded'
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

revoke all on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) to authenticated;

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'project.task_breakdown',
  'tasks.manage',
  '{
    "type": "object",
    "additionalProperties": false,
    "required": ["project_name", "tasks"],
    "properties": {
      "project_name": { "type": "string", "minLength": 2, "maxLength": 180 },
      "tasks": {
        "type": "array",
        "minItems": 1,
        "maxItems": 20,
        "items": {
          "type": "object",
          "additionalProperties": false,
          "required": ["title"],
          "properties": {
            "title": { "type": "string", "minLength": 2, "maxLength": 180 },
            "description": { "type": "string", "maxLength": 1000 },
            "priority": { "type": "string", "enum": ["low", "medium", "high", "urgent"] },
            "due_at": { "type": "string", "format": "date-time" }
          }
        }
      }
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
)
  ) then
    raise exception 'One or more proposed tasks contain invalid fields'
      using errcode = '22023';
  end if;

  if pg_catalog.jsonb_typeof(v_run.tool_trace) <> 'object'
     or v_run.tool_trace->>'plan_ready' <> 'true'
     or pg_catalog.jsonb_typeof(v_run.tool_trace->'calls') <> 'array' then
    raise exception 'AI Agent plan is not finalized'
      using errcode = '55000';
  end if;

  v_planned_at := nullif(v_run.tool_trace->>'planned_at', '')::timestamptz;
  if v_planned_at is null or not exists (
    select 1
      from pg_catalog.jsonb_array_elements(v_run.tool_trace->'calls') as trace(call_data)
     where trace.call_data->>'tool_call_id' = p_tool_call_id::text
       and trace.call_data->>'tool_key' = 'project.task_breakdown'
  ) then
    raise exception 'Project task breakdown is not part of the finalized plan'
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
    raise exception 'A different authorized user must approve this finalized project task breakdown'
      using errcode = '42501';
  end if;

  update public.codex_ai_agent_tool_calls
     set status = 'running',
         started_at = pg_catalog.now(),
         approved_by_uid = case when v_requires_approval then v_run.approved_by_uid else null end,
         approved_at = case when v_requires_approval then v_run.approved_at else null end
   where id = p_tool_call_id;

  for v_item in
    select * from pg_catalog.jsonb_to_recordset(p_tasks)
      as t(title text, description text, priority text, due_at text)
  loop
    insert into public.tasks (
      title, description, status, priority, assigned_to_uid,
      created_by_uid, project_id, due_at
    ) values (
      pg_catalog.left(pg_catalog.btrim(v_item.title), 180),
      pg_catalog.left(coalesce(v_item.description, ''), 1000),
      'todo',
      coalesce(v_item.priority, 'medium'),
      v_uid,
      v_uid,
      v_project.id,
      nullif(v_item.due_at, '')::timestamptz
    )
    returning id into v_task_id;

    v_created := v_created || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'task_id', v_task_id,
        'title', pg_catalog.btrim(v_item.title),
        'status', 'todo',
        'priority', coalesce(v_item.priority, 'medium')
      )
    );
    v_count := v_count + 1;
  end loop;

  v_output := pg_catalog.jsonb_build_object(
    'project_id', v_project.id,
    'project_name', v_project.name,
    'created_count', v_count,
    'tasks', v_created,
    'assigned_to', 'requester',
    'status', 'succeeded'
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

revoke all on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) to authenticated;

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'project.task_breakdown',
  'tasks.manage',
  '{
    "type": "object",
    "additionalProperties": false,
    "required": ["project_name", "tasks"],
    "properties": {
      "project_name": { "type": "string", "minLength": 2, "maxLength": 180 },
      "tasks": {
        "type": "array",
        "minItems": 1,
        "maxItems": 20,
        "items": {
          "type": "object",
          "additionalProperties": false,
          "required": ["title"],
          "properties": {
            "title": { "type": "string", "minLength": 2, "maxLength": 180 },
            "description": { "type": "string", "maxLength": 1000 },
            "priority": { "type": "string", "enum": ["low", "medium", "high", "urgent"] },
            "due_at": { "type": "string", "format": "date-time" }
          }
        }
      }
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
)
  ) then
    raise exception 'One or more proposed tasks contain invalid fields'
      using errcode = '22023';
  end if;

  if pg_catalog.jsonb_typeof(v_run.tool_trace) <> 'object'
     or v_run.tool_trace->>'plan_ready' <> 'true'
     or pg_catalog.jsonb_typeof(v_run.tool_trace->'calls') <> 'array' then
    raise exception 'AI Agent plan is not finalized'
      using errcode = '55000';
  end if;

  v_planned_at := nullif(v_run.tool_trace->>'planned_at', '')::timestamptz;
  if v_planned_at is null or not exists (
    select 1
      from pg_catalog.jsonb_array_elements(v_run.tool_trace->'calls') as trace(call_data)
     where trace.call_data->>'tool_call_id' = p_tool_call_id::text
       and trace.call_data->>'tool_key' = 'project.task_breakdown'
  ) then
    raise exception 'Project task breakdown is not part of the finalized plan'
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
    raise exception 'A different authorized user must approve this finalized project task breakdown'
      using errcode = '42501';
  end if;

  update public.codex_ai_agent_tool_calls
     set status = 'running',
         started_at = pg_catalog.now(),
         approved_by_uid = case when v_requires_approval then v_run.approved_by_uid else null end,
         approved_at = case when v_requires_approval then v_run.approved_at else null end
   where id = p_tool_call_id;

  for v_item in
    select * from pg_catalog.jsonb_to_recordset(p_tasks)
      as t(title text, description text, priority text, due_at text)
  loop
    insert into public.tasks (
      title, description, status, priority, assigned_to_uid,
      created_by_uid, project_id, due_at
    ) values (
      pg_catalog.left(pg_catalog.btrim(v_item.title), 180),
      pg_catalog.left(coalesce(v_item.description, ''), 1000),
      'todo',
      coalesce(v_item.priority, 'medium'),
      v_uid,
      v_uid,
      v_project.id,
      nullif(v_item.due_at, '')::timestamptz
    )
    returning id into v_task_id;

    v_created := v_created || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'task_id', v_task_id,
        'title', pg_catalog.btrim(v_item.title),
        'status', 'todo',
        'priority', coalesce(v_item.priority, 'medium')
      )
    );
    v_count := v_count + 1;
  end loop;

  v_output := pg_catalog.jsonb_build_object(
    'project_id', v_project.id,
    'project_name', v_project.name,
    'created_count', v_count,
    'tasks', v_created,
    'assigned_to', 'requester',
    'status', 'succeeded'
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

revoke all on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) to authenticated;

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'project.task_breakdown',
  'tasks.manage',
  '{
    "type": "object",
    "additionalProperties": false,
    "required": ["project_name", "tasks"],
    "properties": {
      "project_name": { "type": "string", "minLength": 2, "maxLength": 180 },
      "tasks": {
        "type": "array",
        "minItems": 1,
        "maxItems": 20,
        "items": {
          "type": "object",
          "additionalProperties": false,
          "required": ["title"],
          "properties": {
            "title": { "type": "string", "minLength": 2, "maxLength": 180 },
            "description": { "type": "string", "maxLength": 1000 },
            "priority": { "type": "string", "enum": ["low", "medium", "high", "urgent"] },
            "due_at": { "type": "string", "format": "date-time" }
          }
        }
      }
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
)
  ) then
    raise exception 'One or more proposed tasks contain invalid fields'
      using errcode = '22023';
  end if;

  if pg_catalog.jsonb_typeof(v_run.tool_trace) <> 'object'
     or v_run.tool_trace->>'plan_ready' <> 'true'
     or pg_catalog.jsonb_typeof(v_run.tool_trace->'calls') <> 'array' then
    raise exception 'AI Agent plan is not finalized'
      using errcode = '55000';
  end if;

  v_planned_at := nullif(v_run.tool_trace->>'planned_at', '')::timestamptz;
  if v_planned_at is null or not exists (
    select 1
      from pg_catalog.jsonb_array_elements(v_run.tool_trace->'calls') as trace(call_data)
     where trace.call_data->>'tool_call_id' = p_tool_call_id::text
       and trace.call_data->>'tool_key' = 'project.task_breakdown'
  ) then
    raise exception 'Project task breakdown is not part of the finalized plan'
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
    raise exception 'A different authorized user must approve this finalized project task breakdown'
      using errcode = '42501';
  end if;

  update public.codex_ai_agent_tool_calls
     set status = 'running',
         started_at = pg_catalog.now(),
         approved_by_uid = case when v_requires_approval then v_run.approved_by_uid else null end,
         approved_at = case when v_requires_approval then v_run.approved_at else null end
   where id = p_tool_call_id;

  for v_item in
    select * from pg_catalog.jsonb_to_recordset(p_tasks)
      as t(title text, description text, priority text, due_at text)
  loop
    insert into public.tasks (
      title, description, status, priority, assigned_to_uid,
      created_by_uid, project_id, due_at
    ) values (
      pg_catalog.left(pg_catalog.btrim(v_item.title), 180),
      pg_catalog.left(coalesce(v_item.description, ''), 1000),
      'todo',
      coalesce(v_item.priority, 'medium'),
      v_uid,
      v_uid,
      v_project.id,
      nullif(v_item.due_at, '')::timestamptz
    )
    returning id into v_task_id;

    v_created := v_created || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'task_id', v_task_id,
        'title', pg_catalog.btrim(v_item.title),
        'status', 'todo',
        'priority', coalesce(v_item.priority, 'medium')
      )
    );
    v_count := v_count + 1;
  end loop;

  v_output := pg_catalog.jsonb_build_object(
    'project_id', v_project.id,
    'project_name', v_project.name,
    'created_count', v_count,
    'tasks', v_created,
    'assigned_to', 'requester',
    'status', 'succeeded'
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

revoke all on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.execute_codex_ai_agent_project_task_breakdown(uuid, uuid, uuid, text, jsonb) to authenticated;

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'project.task_breakdown',
  'tasks.manage',
  '{
    "type": "object",
    "additionalProperties": false,
    "required": ["project_name", "tasks"],
    "properties": {
      "project_name": { "type": "string", "minLength": 2, "maxLength": 180 },
      "tasks": {
        "type": "array",
        "minItems": 1,
        "maxItems": 20,
        "items": {
          "type": "object",
          "additionalProperties": false,
          "required": ["title"],
          "properties": {
            "title": { "type": "string", "minLength": 2, "maxLength": 180 },
            "description": { "type": "string", "maxLength": 1000 },
            "priority": { "type": "string", "enum": ["low", "medium", "high", "urgent"] },
            "due_at": { "type": "string", "format": "date-time" }
          }
        }
      }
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
