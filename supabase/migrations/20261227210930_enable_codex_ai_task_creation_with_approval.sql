insert into public.codex_ai_agent_tools (
  agent_id,
  tool_key,
  permission_key,
  input_schema,
  approval_required,
  enabled,
  risk_level
)
select
  a.id,
  'tasks.create',
  'tasks.manage',
  jsonb_build_object(
    'type','object',
    'additionalProperties',false,
    'required',jsonb_build_array('title'),
    'properties',jsonb_build_object(
      'title',jsonb_build_object('type','string','minLength',2,'maxLength',180),
      'description',jsonb_build_object('type','string','maxLength',1000),
      'priority',jsonb_build_object('type','string','enum',jsonb_build_array('low','medium','high','urgent')),
      'due_at',jsonb_build_object('type','string','format','date-time')
    )
  ),
  true,
  true,
  'high'
from public.codex_ai_agents a
where a.agent_key='codex_operations_assistant'
  and a.enabled=true
on conflict (agent_id,tool_key)
do update set
  permission_key=excluded.permission_key,
  input_schema=excluded.input_schema,
  approval_required=true,
  enabled=true,
  risk_level='high';
