-- Register approval-gated draft-only quotation creation through the existing atomic RPC.
-- Branch-only: do not apply to Production until rollout approval.

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'quotes.draft',
  'sales.manage',
  '{
    "type": "object",
    "additionalProperties": false,
    "required": ["client_name", "items"],
    "properties": {
      "client_name": { "type": "string", "minLength": 2, "maxLength": 160 },
      "currency": { "type": "string", "enum": ["EGP", "USD", "SAR"] },
      "discount_amount": { "type": "number", "minimum": 0, "maximum": 999999999999.99 },
      "tax_amount": { "type": "number", "minimum": 0, "maximum": 999999999999.99 },
      "valid_until": { "type": "string", "maxLength": 10 },
      "notes": { "type": "string", "maxLength": 1000 },
      "items": {
        "type": "array",
        "minItems": 1,
        "maxItems": 30,
        "items": {
          "type": "object",
          "additionalProperties": false,
          "required": ["description", "quantity", "unit_price"],
          "properties": {
            "description": { "type": "string", "minLength": 2, "maxLength": 300 },
            "quantity": { "type": "number", "minimum": 0.01, "maximum": 1000000 },
            "unit_price": { "type": "number", "minimum": 0, "maximum": 999999999999.99 }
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
