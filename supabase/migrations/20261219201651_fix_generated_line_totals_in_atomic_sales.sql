-- Atomic sales quotation and invoice workflows.
-- Every parent row and its line items are written in the same PostgreSQL transaction.
-- Permission checks are repeated server-side; client-side visibility is not authorization.


create or replace function public.create_codex_sales_quotation(
  p_quote jsonb,
  p_items jsonb
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_quote_id uuid;
  v_client_id uuid;
  v_subtotal numeric(14,2);
  v_discount numeric(14,2);
  v_tax numeric(14,2);
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('sales.manage') then
    raise exception 'Insufficient permissions to create sales quotations'
      using errcode = '42501';
  end if;

  if p_quote is null or pg_catalog.jsonb_typeof(p_quote) <> 'object'
     or p_items is null or pg_catalog.jsonb_typeof(p_items) <> 'array'
     or pg_catalog.jsonb_array_length(p_items) = 0 then
    raise exception 'A quotation and at least one line item are required'
      using errcode = '22023';
  end if;

  v_client_id := nullif(p_quote->>'client_id', '')::uuid;
  if v_client_id is null
     or not exists (select 1 from public.clients c where c.id = v_client_id) then
    raise exception 'A valid client is required'
      using errcode = '23503';
  end if;

  if nullif(pg_catalog.btrim(p_quote->>'quote_number'), '') is null then
    raise exception 'Quotation number is required'
      using errcode = '22023';
  end if;

  if nullif(p_quote->>'opportunity_id', '') is not null
     and not exists (
       select 1 from public.sales_opportunities o
        where o.id = (p_quote->>'opportunity_id')::uuid
          and o.client_id = v_client_id
     ) then
    raise exception 'The selected opportunity does not belong to this client'
      using errcode = '23503';
  end if;

  if exists (
    select 1
      from pg_catalog.jsonb_to_recordset(p_items)
        as i(description text, quantity numeric, unit_price numeric)
     where nullif(pg_catalog.btrim(i.description), '') is null
        or i.quantity is null or i.quantity <= 0
        or i.unit_price is null or i.unit_price < 0
  ) then
    raise exception 'Quotation items must have a description, positive quantity, and non-negative price'
      using errcode = '22023';
  end if;

  select pg_catalog.round(pg_catalog.sum(i.quantity * i.unit_price), 2)
    into v_subtotal
    from pg_catalog.jsonb_to_recordset(p_items)
      as i(description text, quantity numeric, unit_price numeric);

  v_discount := coalesce(nullif(p_quote->>'discount_amount', '')::numeric, 0);
  v_tax := coalesce(nullif(p_quote->>'tax_amount', '')::numeric, 0);

  if v_discount < 0 or v_discount > v_subtotal or v_tax < 0 then
    raise exception 'Quotation discount or tax is outside the allowed range'
      using errcode = '22023';
  end if;

  insert into public.sales_quotations (
    opportunity_id, client_id, quote_number, status, currency,
    subtotal, discount_amount, tax_amount, total_amount,
    valid_until, notes, created_by_uid
  ) values (
    nullif(p_quote->>'opportunity_id', '')::uuid,
    v_client_id,
    pg_catalog.btrim(p_quote->>'quote_number'),
    'draft',
    coalesce(nullif(p_quote->>'currency', ''), 'EGP'),
    v_subtotal,
    v_discount,
    v_tax,
    v_subtotal - v_discount + v_tax,
    nullif(p_quote->>'valid_until', '')::date,
    nullif(p_quote->>'notes', ''),
    v_actor_uid
  )
  returning id into v_quote_id;

  insert into public.sales_quotation_items (
    quotation_id, description, quantity, unit_price
  )
  select
    v_quote_id, pg_catalog.btrim(i.description), i.quantity, i.unit_price
  from pg_catalog.jsonb_to_recordset(p_items)
    as i(description text, quantity numeric, unit_price numeric);

  return v_quote_id;
end;
$function$;

revoke all on function public.create_codex_sales_quotation(jsonb, jsonb)
  from public, anon;
grant execute on function public.create_codex_sales_quotation(jsonb, jsonb)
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
  v_invoice_id uuid;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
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

  insert into public.client_invoices (
    client_id, quotation_id, invoice_number, status, currency,
    issue_date, due_date, subtotal, discount_amount, tax_amount,
    total_amount, paid_amount, notes, created_by_uid
  ) values (
    v_quote.client_id,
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
    invoice_id, description, quantity, unit_price
  )
  select
    v_invoice_id, qi.description, qi.quantity, qi.unit_price
  from public.sales_quotation_items qi
  where qi.quotation_id = p_quotation_id;

  return v_invoice_id;
end;
$function$;

revoke all on function public.create_codex_invoice_from_quotation(uuid, jsonb)
  from public, anon;
grant execute on function public.create_codex_invoice_from_quotation(uuid, jsonb)
  to authenticated;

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
  v_actor_uid text := private.current_firebase_uid();
  v_quote public.sales_quotations%rowtype;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('sales.manage') then
    raise exception 'Insufficient permissions to update quotations'
      using errcode = '42501';
  end if;

  if p_status not in ('draft', 'sent', 'accepted', 'rejected', 'expired') then
    raise exception 'Invalid quotation status'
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

  if v_quote.status in ('accepted', 'rejected', 'expired')
     and p_status <> v_quote.status then
    raise exception 'A final quotation status cannot be changed'
      using errcode = '22023';
  end if;

  if v_quote.status = 'draft' and p_status not in ('draft', 'sent', 'rejected', 'expired') then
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
     where id = v_quote.opportunity_id;
  end if;
end;
$function$;

revoke all on function public.update_codex_sales_quotation_status(uuid, text)
  from public, anon;
grant execute on function public.update_codex_sales_quotation_status(uuid, text)
  to authenticated;

