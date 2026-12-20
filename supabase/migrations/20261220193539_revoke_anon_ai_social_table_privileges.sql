-- Remove legacy anon table grants from authenticated-only AI and social data.
-- Edge functions use their trusted service role; client access remains governed
-- by authenticated grants and existing RLS policies.

begin;

revoke all on table
  public.codex_ai_agent_memory,
  public.codex_ai_agent_run_approvals,
  public.codex_ai_agent_runs,
  public.codex_ai_agent_tool_calls,
  public.codex_ai_agent_tools,
  public.codex_ai_agents,
  public.social_account_metrics,
  public.social_accounts
from public, anon;

do $verification$
declare
  v_table text;
  v_privilege text;
begin
  foreach v_table in array array[
    'public.codex_ai_agent_memory',
    'public.codex_ai_agent_run_approvals',
    'public.codex_ai_agent_runs',
    'public.codex_ai_agent_tool_calls',
    'public.codex_ai_agent_tools',
    'public.codex_ai_agents',
    'public.social_account_metrics',
    'public.social_accounts'
  ] loop
    foreach v_privilege in array array[
      'SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'
    ] loop
      if has_table_privilege('anon', v_table, v_privilege) then
        raise exception 'Anon retains % on %', v_privilege, v_table;
      end if;
    end loop;
  end loop;
end;
$verification$;

commit;
