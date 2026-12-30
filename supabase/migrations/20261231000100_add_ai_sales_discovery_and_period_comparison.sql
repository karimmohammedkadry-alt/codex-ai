-- Register read-only sales opportunity discovery and historical activity comparison.
-- These are feature-branch additions only; do not apply to Production without rollout approval.

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  tools.tool_key,
  tools.permission_key,
  tools.input_schema,
  false,
  true,
  'low'
from public.codex_ai_agents as agent
cross join (
  values
    (
      'sales.opportunities.discover',
      'sales.view',
      '{
        "type": "object",
        "additionalProperties": false,
        "properties": {
          "recent_client_days": { "type": "integer", "minimum": 1, "maximum": 365 },
          "limit": { "type": "integer", "minimum": 1, "maximum": 100 }
        }
      }'::jsonb
    ),
    (
      'performance.compare_periods',
      'ai.view',
      '{
        "type": "object",
        "additionalProperties": false,
        "properties": {
          "period_days": { "type": "integer", "minimum": 7, "maximum": 90 },
          "limit": { "type": "integer", "minimum": 1, "maximum": 500 }
        }
      }'::jsonb
    )
) as tools(tool_key, permission_key, input_schema)
where agent.agent_key = 'codex_operations_assistant'
on conflict (agent_id, tool_key) do update
set permission_key = excluded.permission_key,
    input_schema = excluded.input_schema,
    approval_required = excluded.approval_required,
    enabled = excluded.enabled,
    risk_level = excluded.risk_level;
