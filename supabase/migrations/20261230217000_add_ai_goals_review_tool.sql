-- Register RLS-scoped goal review for visible employee targets.
-- Branch-only: do not apply to Production until rollout approval.

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'goals.review',
  'targets.view',
  '{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "period_type": { "type": "string", "minLength": 1, "maxLength": 30 },
    "limit": { "type": "integer", "minimum": 1, "maximum": 500 }
  }
}'::jsonb,
  false,
  true,
  'low'
from public.codex_ai_agents as agent
where agent.agent_key = 'codex_operations_assistant'
on conflict (agent_id, tool_key) do update
set
  permission_key = excluded.permission_key,
  input_schema = excluded.input_schema,
  approval_required = excluded.approval_required,
  enabled = excluded.enabled,
  risk_level = excluded.risk_level;
