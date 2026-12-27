-- Preserve the full sales-to-cash relationship when a quotation has a contract/project.
-- Existing issued invoices remain immutable; project conversion only enriches draft invoices.

create or replace function public.create_codex_invoice_from_quotation(
  p_quotation_id uuid,
  p_invoice jsonb
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_quote public.sales_quotations%rowtype;
  v_contract_id uuid;
  v_project_id uuid;
  v_invoice_id uuid;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.view')
     or not private.has_codex_permission('finance.manage') then
    raise exception 'Insufficient permissions to create invoices'
      using errcode = '42501';
  end if;

  if p_quotation_id is null
     or p_invoice is null
     or pg_catalog.jsonb_typeof(p_invoice) <> 'object'
     or nullif(pg_catalog.btrim(p_invoice->>'invoice_number'), '') is null then
    raise exception 'A quotation and invoice number are required'
      using errcode = '22023';
  end if;

  if nullif(p_invoice->>'due_date', '') is not null
     and nullif(p_invoice->>'due_date', '')::date
         < coalesce(nullif(p_invoice->>'issue_date', '')::date, current_date) then
    raise exception 'Invoice due date cannot be earlier than its issue date'
      using errcode = '22023';
  end if;

  select *
    into v_quote
    from public.sales_quotations q
   where q.id = p_quotation_id
   for update;

  if not found then
    raise exception 'Quotation not found'
      using errcode = 'P0002';
  end if;

  if v_quote.status <> 'accepted' then
    raise exception 'Only an accepted quotation can be invoiced'
      using errcode = '22023';
  end if;

  if exists (
    select 1 from public.client_invoices i
     where i.quotation_id = p_quotation_id
       and i.status <> 'cancelled'
  ) then
    raise exception 'An active invoice already exists for this quotation'
      using errcode = '23505';
  end if;

  if not exists (
    select 1 from public.sales_quotation_items qi
     where qi.quotation_id = p_quotation_id
  ) then
    raise exception 'Quotation has no line items'
      using errcode = '22023';
  end if;

  -- Reuse the unique contract created from this accepted quotation, if present.
  -- Its project link is populated only after the contract is activated and converted.
  select c.id, c.project_id
    into v_contract_id, v_project_id
    from public.client_contracts c
   where c.source_quotation_id = p_quotation_id
     and c.client_id = v_quote.client_id
   limit 1;

  insert into public.client_invoices (
    client_id, contract_id, project_id, quotation_id,
    invoice_number, status, currency, issue_date, due_date,
    subtotal, discount_amount, tax_amount, total_amount,
    paid_amount, notes, created_by_uid
  ) values (
    v_quote.client_id,
    v_contract_id,
    v_project_id,
    v_quote.id,
    pg_catalog.btrim(p_invoice->>'invoice_number'),
    'draft',
    v_quote.currency,
    coalesce(nullif(p_invoice->>'issue_date', '')::date, current_date),
    nullif(p_invoice->>'due_date', '')::date,
    v_quote.subtotal,
    v_quote.discount_amount,
    v_quote.tax_amount,
    v_quote.total_amount,
    0,
    nullif(p_invoice->>'notes', ''),
    v_actor_uid
  )
  returning id into v_invoice_id;

  insert into public.client_invoice_items (
    invoice_id, description, quantity, unit_price, line_total
  )
  select
    v_invoice_id, qi.description, qi.quantity, qi.unit_price,
    coalesce(qi.line_total, pg_catalog.round(qi.quantity * qi.unit_price, 2))
  from public.sales_quotation_items qi
  where qi.quotation_id = p_quotation_id;

  return v_invoice_id;
end;
$function$;

revoke all on function public.create_codex_invoice_from_quotation(uuid, jsonb)
  from public, anon;
grant execute on function public.create_codex_invoice_from_quotation(uuid, jsonb)
  to authenticated;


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

  -- A linked draft invoice must be updated in the same transaction as the
  -- contract's project link. Require finance permission up front so the
  -- invoker-RLS update cannot be silently skipped and leave stale references.
  if c.source_quotation_id is not null
     and exists (
       select 1
         from public.client_invoices i
        where i.quotation_id = c.source_quotation_id
          and i.client_id = c.client_id
          and i.status = 'draft'
     )
     and not private.has_codex_permission('finance.manage') then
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

  -- Link any still-draft invoice from this quotation to the newly-created
  -- project and contract. Issued invoices are intentionally not rewritten.
  if c.source_quotation_id is not null
     and private.has_codex_permission('finance.manage') then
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

  if private.has_codex_permission('finance.manage') then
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
