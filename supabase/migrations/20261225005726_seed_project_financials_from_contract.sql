-- Keep project profitability initialized when an active contract is converted.
-- Finance data is seeded only when the actor already has finance.manage;
-- project creation remains available to contract/project managers without finance rights.
create or replace function public.create_project_from_contract(p_contract_id uuid)
returns uuid
language plpgsql
set search_path to ''
as $function$
declare
  c public.client_contracts%rowtype;
  v_uid text;
  v_project_id uuid;
begin
  v_uid := private.current_firebase_uid();

  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('contracts.manage')
     or not private.has_codex_permission('projects.manage') then
    raise exception 'Insufficient permissions to convert contract to project'
      using errcode = '42501';
  end if;

  if p_contract_id is null then
    raise exception 'Contract ID is required'
      using errcode = '22023';
  end if;

  select *
    into c
    from public.client_contracts
   where id = p_contract_id
   for update;

  if not found then
    raise exception 'Contract not found'
      using errcode = 'P0002';
  end if;

  if c.status <> 'active' then
    raise exception 'Only active contracts can be converted to projects'
      using errcode = '23514';
  end if;

  if c.project_id is not null then
    raise exception 'This contract is already linked to a project'
      using errcode = '23505';
  end if;

  insert into public.projects (
    name, description, status, priority, start_date,
    client_id, owner_uid, created_by_uid
  )
  values (
    c.title,
    coalesce(c.description, 'Project created from contract ' || coalesce(c.contract_number, c.id::text)),
    'planned',
    'medium',
    current_date,
    c.client_id,
    v_uid,
    v_uid
  )
  returning id into v_project_id;

  update public.client_contracts
     set project_id = v_project_id,
         updated_at = pg_catalog.now()
   where id = p_contract_id;

  if private.has_codex_permission('finance.manage') then
    insert into public.project_financials (
      project_id,
      contract_amount,
      estimated_cost,
      actual_cost,
      currency,
      updated_by_uid
    )
    values (
      v_project_id,
      coalesce(c.contract_value, 0),
      0,
      0,
      coalesce(nullif(c.currency, ''), 'EGP'),
      v_uid
    )
    on conflict (project_id) do nothing;
  end if;

  return v_project_id;
end;
$function$;

do $verification$
begin
  if not exists (
    select 1
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = 'create_project_from_contract'
       and not p.prosecdef
  ) then
    raise exception 'Contract conversion must remain SECURITY INVOKER';
  end if;

  if has_function_privilege('anon', 'public.create_project_from_contract(uuid)', 'EXECUTE') then
    raise exception 'Anonymous contract conversion execution must remain revoked';
  end if;

  if not has_function_privilege('authenticated', 'public.create_project_from_contract(uuid)', 'EXECUTE') then
    raise exception 'Authenticated contract conversion execution is missing';
  end if;
end;
$verification$;
