-- Remove table-level DDL-style privileges from authenticated AI and social clients.
-- Normal RLS-governed CRUD and social_posts column-level updates are preserved.

begin;

revoke truncate, references, trigger on table
  public.codex_ai_agent_memory,
  public.codex_ai_agent_run_approvals,
  public.codex_ai_agent_runs,
  public.codex_ai_agent_tool_calls,
  public.codex_ai_agent_tools,
  public.codex_ai_agents,
  public.social_account_metrics,
  public.social_accounts,
  public.social_campaign_metrics,
  public.social_campaigns,
  public.social_posts
from public, anon, authenticated;

do $verification$
declare
  v_table text;
begin
  foreach v_table in array array[
    'public.codex_ai_agent_memory',
    'public.codex_ai_agent_run_approvals',
    'public.codex_ai_agent_runs',
    'public.codex_ai_agent_tool_calls',
    'public.codex_ai_agent_tools',
    'public.codex_ai_agents',
    'public.social_account_metrics',
    'public.social_accounts',
    'public.social_campaign_metrics',
    'public.social_campaigns',
    'public.social_posts'
  ] loop
    if has_table_privilege('authenticated', v_table, 'TRUNCATE')
       or has_table_privilege('authenticated', v_table, 'REFERENCES')
       or has_table_privilege('authenticated', v_table, 'TRIGGER') then
      raise exception 'Authenticated retains non-DML table privilege on %', v_table;
    end if;
  end loop;
end;
$verification$;

commit;
