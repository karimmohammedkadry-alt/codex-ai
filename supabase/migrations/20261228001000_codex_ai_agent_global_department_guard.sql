-- Enforce the same global-Agent boundary at the database RPC as in the runtime and worker.
-- Agents without a department (or scoped to management) are Owner/Admin-only.
create or replace function public.request_codex_ai_agent_run(
  p_agent_id uuid,
  p_input_summary text
)
returns uuid
language plpgsql
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_actor_role text;
  v_actor_department text;
  v_agent_department text;
  v_agent public.codex_ai_agents%rowtype;
  v_run_id uuid;
  v_requires_approval boolean;
begin
  v_actor_role := pg_catalog.lower(pg_catalog.btrim(
    coalesce(private.current_codex_role_key(), '')
  ));

  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.view') then
    raise exception 'Insufficient permissions to request an AI agent run'
      using errcode = '42501';
  end if;

  select department into v_actor_department
    from public.app_users
   where firebase_uid = v_uid and is_active = true;

  select * into v_agent
    from public.codex_ai_agents
   where id = p_agent_id and enabled = true;
  if not found then
    raise exception 'Enabled AI agent not found' using errcode = 'P0002';
  end if;

  v_agent_department := pg_catalog.lower(pg_catalog.btrim(coalesce(v_agent.department_key, '')));
  v_actor_department := pg_catalog.lower(pg_catalog.btrim(coalesce(v_actor_department, '')));
  if v_agent_department = 'media' then v_agent_department := 'social'; end if;
  if v_actor_department = 'media' then v_actor_department := 'social'; end if;

  -- Fail closed: a missing/unknown role is not privileged, and a global or
  -- management Agent must never be requestable by a regular department user.
  if v_actor_role not in ('owner', 'admin')
     and (
       v_agent_department = ''
       or v_agent_department = 'management'
       or v_agent_department is distinct from v_actor_department
     ) then
    raise exception 'This Agent is outside your department scope'
      using errcode = '42501';
  end if;

  if exists (
    select 1 from public.codex_ai_agent_tools t
     where t.agent_id = p_agent_id
       and t.enabled = true
       and not private.has_codex_permission(t.permission_key)
  ) then
    raise exception 'The current user lacks one or more permissions required by this agent'
      using errcode = '42501';
  end if;

  select
    v_agent.requires_approval_by_default
    or exists (
      select 1 from public.codex_ai_agent_tools t
       where t.agent_id = p_agent_id
         and t.enabled = true
         and (t.approval_required or t.risk_level in ('high','critical'))
    )
  into v_requires_approval;

  insert into public.codex_ai_agent_runs (
    agent_id, requested_by_uid, status, input_summary,
    approval_required, model_provider, model_name
  ) values (
    p_agent_id, v_uid,
    case when v_requires_approval then 'awaiting_approval' else 'queued' end,
    nullif(pg_catalog.btrim(p_input_summary), ''),
    v_requires_approval,
    v_agent.model_provider,
    v_agent.model_name
  )
  returning id into v_run_id;

  if v_requires_approval then
    insert into public.codex_ai_agent_run_approvals(run_id, requested_by_uid)
    values (v_run_id, v_uid);
  end if;
  return v_run_id;
end;
$function$;
