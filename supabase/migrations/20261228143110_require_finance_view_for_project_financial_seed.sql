-- Finance mutations during contract-to-project conversion require both
-- finance.manage and finance.view, matching the rest of the finance workflows.
-- Project conversion itself remains available to authorized contract/project
-- managers when no linked draft invoice needs finance access.

begin;

create or replace function public.create_project_from_contract(p_contract_id uuid)
returns uuid
language plpgsql
set search_path to ''
as $function$
declare
  c public.client_contracts%rowtype;
  v_uid text;
  v_project_id uuid;
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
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

  select * into c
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

  if c.source_quotation_id is not null
     and exists (
       select 1
         from public.client_invoices i
        where i.quotation_id = c.source_quotation_id
          and i.client_id = c.client_id
          and i.status = 'draft'
     )
     and not (
       private.has_codex_permission('finance.manage')
       and private.has_codex_permission('finance.view')
     ) then
    raise exception 'Finance management permission is required to convert a contract with a linked draft invoice'
      using errcode = '42501';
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
    v_cairo_business_date,
    c.client_id,
    v_uid,
    v_uid
  )
  returning id into v_project_id;

  update public.client_contracts
     set project_id = v_project_id,
         updated_at = pg_catalog.now()
   where id = p_contract_id;

  if c.source_quotation_id is not null
     and private.has_codex_permission('finance.manage')
     and private.has_codex_permission('finance.view') then
    update public.client_invoices
       set contract_id = p_contract_id,
           project_id = v_project_id,
           updated_at = pg_catalog.now()
     where quotation_id = c.source_quotation_id
       and client_id = c.client_id
       and status = 'draft'
       and (contract_id is null or contract_id = p_contract_id)
       and (project_id is null or project_id = v_project_id);
  end if;

  if private.has_codex_permission('finance.manage')
     and private.has_codex_permission('finance.view') then
    insert into public.project_financials (
      project_id, contract_amount, estimated_cost, actual_cost,
      currency, updated_by_uid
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

revoke all on function public.create_project_from_contract(uuid)
  from public, anon;
grant execute on function public.create_project_from_contract(uuid)
  to authenticated;

do $verification$
declare
  v_definition text;
begin
  select pg_catalog.pg_get_functiondef(
    'public.create_project_from_contract(uuid)'::regprocedure
  ) into v_definition;

  if position('finance.manage' in v_definition) = 0
     or position('finance.view' in v_definition) = 0
     or position($unsafe$if private.has_codex_permission('finance.manage') then$unsafe$ in v_definition) > 0
     or position('Africa/Cairo' in v_definition) = 0
     or position('status = ''draft''' in v_definition) = 0 then
    raise exception 'Contract conversion is missing finance permission or Cairo-date guards';
  end if;

  if (select prosecdef from pg_catalog.pg_proc
       where oid = 'public.create_project_from_contract(uuid)'::regprocedure) then
    raise exception 'Contract-to-project conversion must remain SECURITY INVOKER';
  end if;

  if has_function_privilege('anon',
       'public.create_project_from_contract(uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.create_project_from_contract(uuid)', 'EXECUTE') then
    raise exception 'Contract-to-project conversion grants are invalid';
  end if;
end;
$verification$;

commit;
