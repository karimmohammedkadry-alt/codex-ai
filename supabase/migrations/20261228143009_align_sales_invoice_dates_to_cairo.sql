-- Keep quotation expiry and quote-derived invoice dates aligned to Cairo.
-- Also preserve the latest own-sales permission and contract/project linkage rules.

begin;

create or replace function public.update_codex_sales_quotation_status(
  p_quotation_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor text := private.current_firebase_uid();
  v_quote public.sales_quotations%rowtype;
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
begin
  if v_actor is null
     or not private.is_active_codex_account()
     or not (
       private.has_codex_permission('sales.manage')
       or private.has_codex_permission('sales.create_own')
     ) then
    raise exception 'Insufficient permissions to update quotations'
      using errcode = '42501';
  end if;

  if p_status not in ('draft', 'sent', 'accepted', 'rejected', 'expired') then
    raise exception 'Invalid quotation status'
      using errcode = '22023';
  end if;

  select * into v_quote
    from public.sales_quotations q
   where q.id = p_quotation_id
   for update;

  if not found then
    raise exception 'Quotation not found'
      using errcode = 'P0002';
  end if;

  if not private.has_codex_permission('sales.manage') then
    if v_quote.created_by_uid is distinct from v_actor then
      raise exception 'Sales members may only update quotations they created'
        using errcode = '42501';
    end if;

    if v_quote.opportunity_id is not null
       and not exists (
         select 1 from public.sales_opportunities o
          where o.id = v_quote.opportunity_id
            and o.owner_uid = v_actor
            and o.client_id = v_quote.client_id
       ) then
      raise exception 'Sales members may only transition quotations linked to their own opportunities'
        using errcode = '42501';
    end if;
  end if;

  if p_status = 'accepted'
     and v_quote.valid_until is not null
     and v_quote.valid_until < v_cairo_business_date then
    raise exception 'Expired quotations cannot be accepted; extend the validity date first'
      using errcode = '22023';
  end if;

  if v_quote.status in ('accepted', 'rejected', 'expired')
     and p_status <> v_quote.status then
    raise exception 'A final quotation status cannot be changed'
      using errcode = '22023';
  end if;

  if v_quote.status = 'draft'
     and p_status not in ('draft', 'sent', 'rejected', 'expired') then
    raise exception 'Invalid quotation status transition'
      using errcode = '22023';
  end if;

  update public.sales_quotations
     set status = p_status,
         updated_at = pg_catalog.now()
   where id = p_quotation_id;

  if p_status = 'accepted' and v_quote.opportunity_id is not null then
    update public.sales_opportunities
       set stage = 'won',
           probability = 100,
           updated_at = pg_catalog.now()
     where id = v_quote.opportunity_id
       and client_id = v_quote.client_id;
  end if;
end;
$function$;

revoke all on function public.update_codex_sales_quotation_status(uuid,text)
  from public, anon;
grant execute on function public.update_codex_sales_quotation_status(uuid,text)
  to authenticated;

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
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
  v_issue_date date;
  v_due_date date;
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

  v_issue_date := coalesce(
    nullif(p_invoice->>'issue_date', '')::date,
    v_cairo_business_date
  );
  v_due_date := nullif(p_invoice->>'due_date', '')::date;

  if v_due_date is not null and v_due_date < v_issue_date then
    raise exception 'Invoice due date cannot be earlier than its issue date'
      using errcode = '22023';
  end if;

  select * into v_quote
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
    v_issue_date,
    v_due_date,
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

revoke all on function public.create_codex_invoice_from_quotation(uuid,jsonb)
  from public, anon;
grant execute on function public.create_codex_invoice_from_quotation(uuid,jsonb)
  to authenticated;

do $verification$
declare
  v_quote_def text;
  v_invoice_def text;
begin
  select pg_catalog.pg_get_functiondef(
    'public.update_codex_sales_quotation_status(uuid,text)'::regprocedure
  ) into v_quote_def;
  select pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure
  ) into v_invoice_def;

  if position('Africa/Cairo' in v_quote_def) = 0
     or position('v_cairo_business_date' in v_quote_def) = 0
     or position('sales.create_own' in v_quote_def) = 0 then
    raise exception 'Quotation lifecycle function is missing Cairo-date or own-sales guards';
  end if;

  if position('Africa/Cairo' in v_invoice_def) = 0
     or position('v_issue_date' in v_invoice_def) = 0
     or position('client_contracts' in v_invoice_def) = 0 then
    raise exception 'Quotation invoice function is missing Cairo-date or contract linkage';
  end if;

  if has_function_privilege('anon',
       'public.update_codex_sales_quotation_status(uuid,text)', 'EXECUTE')
     or has_function_privilege('anon',
       'public.create_codex_invoice_from_quotation(uuid,jsonb)', 'EXECUTE') then
    raise exception 'Anonymous execution must remain revoked';
  end if;
end;
$verification$;

commit;
