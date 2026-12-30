-- Register aggregate-only client follow-up suggestions.
-- Branch-only: do not apply to Production until rollout approval.

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'followups.suggest',
  'clients.view',
  '{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "days": { "type": "integer", "minimum": 1, "maximum": 90 },
    "limit": { "type": "integer", "minimum": 1, "maximum": 1000 }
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
