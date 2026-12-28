-- Align quote/invoice header subtotals with the generated, currency-rounded
-- line_total values. Summing raw products and rounding once can disagree with
-- the sum of individually rounded lines. Also default direct invoice dates to Cairo.

begin;

create or replace function public.create_codex_sales_quotation(
  p_quote jsonb,
  p_items jsonb
)
returns uuid
language plpgsql
security invoker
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
     or not (
       private.has_codex_permission('sales.manage')
       or private.has_codex_permission('sales.create_own')
     ) then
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
          and (
            private.has_codex_permission('sales.manage')
            or (
              private.has_codex_permission('sales.create_own')
              and o.owner_uid = v_actor_uid
            )
          )
     ) then
    raise exception 'The selected opportunity is not accessible or does not belong to the selected client'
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

  select pg_catalog.sum(pg_catalog.round(i.quantity * i.unit_price, 2))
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

revoke all on function public.create_codex_sales_quotation(jsonb,jsonb)
  from public, anon;
grant execute on function public.create_codex_sales_quotation(jsonb,jsonb)
  to authenticated;

create or replace function private.reconcile_draft_invoice_totals_from_items()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_invoice_id uuid;
  v_item_count bigint;
  v_subtotal numeric(14,2);
  v_discount numeric(14,2);
  v_tax numeric(14,2);
  v_status text;
begin
  v_invoice_id := case when tg_op = 'DELETE' then old.invoice_id else new.invoice_id end;

  select i.status, coalesce(i.discount_amount, 0), coalesce(i.tax_amount, 0)
    into v_status, v_discount, v_tax
    from public.client_invoices i
   where i.id = v_invoice_id
   for update;

  if not found then
    raise exception 'Invoice for line item does not exist'
      using errcode = '23503';
  end if;

  if v_status <> 'draft' then
    raise exception 'Only draft invoice totals can be reconciled from line items'
      using errcode = '23514';
  end if;

  select count(*), coalesce(pg_catalog.sum(line_total), 0)::numeric(14,2)
    into v_item_count, v_subtotal
    from public.client_invoice_items
   where invoice_id = v_invoice_id;

  if v_item_count = 0 then
    raise exception 'An invoice must contain at least one line item'
      using errcode = '23514';
  end if;

  if v_discount < 0 or v_discount > v_subtotal or v_tax < 0 then
    raise exception 'Invoice discount or tax is outside the allowed range after line item changes'
      using errcode = '23514';
  end if;

  update public.client_invoices
     set subtotal = v_subtotal,
         total_amount = v_subtotal - v_discount + v_tax,
         updated_at = pg_catalog.now()
   where id = v_invoice_id;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

revoke all on function private.reconcile_draft_invoice_totals_from_items()
  from public, anon, authenticated;

create or replace function public.create_codex_invoice(
  p_invoice jsonb,
  p_items jsonb
)
returns uuid
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_client_id uuid;
  v_invoice_id uuid;
  v_subtotal numeric(14,2);
  v_discount numeric(14,2);
  v_tax numeric(14,2);
  v_issue_date date;
  v_due_date date;
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage')
     or not private.has_codex_permission('finance.view') then
    raise exception 'Insufficient permissions to create invoices'
      using errcode = '42501';
  end if;

  if p_invoice is null or pg_catalog.jsonb_typeof(p_invoice) <> 'object'
     or p_items is null or pg_catalog.jsonb_typeof(p_items) <> 'array'
     or pg_catalog.jsonb_array_length(p_items) = 0 then
    raise exception 'An invoice and at least one line item are required'
      using errcode = '22023';
  end if;

  v_client_id := nullif(p_invoice->>'client_id', '')::uuid;
  if v_client_id is null
     or not exists (select 1 from public.clients c where c.id = v_client_id) then
    raise exception 'A valid client is required'
      using errcode = '23503';
  end if;

  if nullif(pg_catalog.btrim(p_invoice->>'invoice_number'), '') is null then
    raise exception 'Invoice number is required'
      using errcode = '22023';
  end if;

  if exists (
    select 1
      from pg_catalog.jsonb_to_recordset(p_items)
        as i(description text, quantity numeric, unit_price numeric)
     where nullif(pg_catalog.btrim(i.description), '') is null
        or i.quantity is null or i.quantity <= 0
        or i.unit_price is null or i.unit_price < 0
  ) then
    raise exception 'Invoice items must have a description, positive quantity, and non-negative price'
      using errcode = '22023';
  end if;

  select pg_catalog.sum(pg_catalog.round(i.quantity * i.unit_price, 2))
    into v_subtotal
    from pg_catalog.jsonb_to_recordset(p_items)
      as i(description text, quantity numeric, unit_price numeric);

  v_discount := coalesce(nullif(p_invoice->>'discount_amount', '')::numeric, 0);
  v_tax := coalesce(nullif(p_invoice->>'tax_amount', '')::numeric, 0);
  v_issue_date := coalesce(
    nullif(p_invoice->>'issue_date', '')::date,
    v_cairo_business_date
  );
  v_due_date := nullif(p_invoice->>'due_date', '')::date;

  if v_discount < 0 or v_discount > v_subtotal or v_tax < 0
     or (v_due_date is not null and v_due_date < v_issue_date) then
    raise exception 'Invoice discount, tax, or due date is outside the allowed range'
      using errcode = '22023';
  end if;

  insert into public.client_invoices (
    client_id, invoice_number, status, currency, issue_date, due_date,
    subtotal, discount_amount, tax_amount, total_amount, paid_amount,
    created_by_uid
  ) values (
    v_client_id,
    pg_catalog.btrim(p_invoice->>'invoice_number'),
    'draft',
    coalesce(nullif(p_invoice->>'currency', ''), 'EGP'),
    v_issue_date,
    v_due_date,
    v_subtotal,
    v_discount,
    v_tax,
    v_subtotal - v_discount + v_tax,
    0,
    v_actor_uid
  )
  returning id into v_invoice_id;

  insert into public.client_invoice_items (
    invoice_id, description, quantity, unit_price
  )
  select v_invoice_id, pg_catalog.btrim(i.description), i.quantity, i.unit_price
    from pg_catalog.jsonb_to_recordset(p_items)
      as i(description text, quantity numeric, unit_price numeric);

  return v_invoice_id;
end;
$function$;

revoke all on function public.create_codex_invoice(jsonb,jsonb)
  from public, anon;
grant execute on function public.create_codex_invoice(jsonb,jsonb)
  to authenticated;

do $verification$
declare
  v_quote_def text;
  v_reconcile_def text;
  v_invoice_def text;
begin
  select pg_catalog.pg_get_functiondef(
    'public.create_codex_sales_quotation(jsonb,jsonb)'::regprocedure
  ) into v_quote_def;
  select pg_catalog.pg_get_functiondef(
    'private.reconcile_draft_invoice_totals_from_items()'::regprocedure
  ) into v_reconcile_def;
  select pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice(jsonb,jsonb)'::regprocedure
  ) into v_invoice_def;

  if position('sum(pg_catalog.round(i.quantity * i.unit_price, 2))' in v_quote_def) = 0
     or position('sales.create_own' in v_quote_def) = 0 then
    raise exception 'Quotation subtotal rounding or own-sales permission is missing';
  end if;

  if position('sum(line_total)' in v_reconcile_def) = 0 then
    raise exception 'Draft invoice reconciliation must sum generated rounded line totals';
  end if;

  if position('sum(pg_catalog.round(i.quantity * i.unit_price, 2))' in v_invoice_def) = 0
     or position('Africa/Cairo' in v_invoice_def) = 0 then
    raise exception 'Direct invoice creation must use rounded line totals and Cairo issue date';
  end if;
end;
$verification$;

commit;
