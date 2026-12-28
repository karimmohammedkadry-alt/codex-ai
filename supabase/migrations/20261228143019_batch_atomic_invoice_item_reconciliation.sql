-- Prevent row-level reconciliation from rejecting a valid multi-line invoice
-- while its line items are still being inserted. Atomic invoice RPCs batch the
-- inserts, then reconcile once from generated line_total values.

begin;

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
  if coalesce(pg_catalog.current_setting('codex.invoice_items_batch_rpc', true), 'off') = 'on' then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;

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

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;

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
    select 1 from pg_catalog.jsonb_to_recordset(p_items)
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
  v_issue_date := coalesce(nullif(p_invoice->>'issue_date', '')::date, v_cairo_business_date);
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
    v_client_id, pg_catalog.btrim(p_invoice->>'invoice_number'), 'draft',
    coalesce(nullif(p_invoice->>'currency', ''), 'EGP'),
    v_issue_date, v_due_date, v_subtotal, v_discount, v_tax,
    v_subtotal - v_discount + v_tax, 0, v_actor_uid
  )
  returning id into v_invoice_id;

  perform pg_catalog.set_config('codex.invoice_items_batch_rpc', 'on', true);

  insert into public.client_invoice_items (
    invoice_id, description, quantity, unit_price
  )
  select v_invoice_id, pg_catalog.btrim(i.description), i.quantity, i.unit_price
    from pg_catalog.jsonb_to_recordset(p_items)
      as i(description text, quantity numeric, unit_price numeric);

  select coalesce(pg_catalog.sum(line_total), 0)::numeric(14,2)
    into v_subtotal
    from public.client_invoice_items
   where invoice_id = v_invoice_id;

  update public.client_invoices
     set subtotal = v_subtotal,
         total_amount = v_subtotal - v_discount + v_tax,
         updated_at = pg_catalog.now()
   where id = v_invoice_id;

  perform pg_catalog.set_config('codex.invoice_items_batch_rpc', 'off', true);

  return v_invoice_id;
end;
$function$;

revoke all on function public.create_codex_invoice(jsonb,jsonb)
  from public, anon;
grant execute on function public.create_codex_invoice(jsonb,jsonb)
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
  v_subtotal numeric(14,2);
  v_issue_date date;
  v_due_date date;
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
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

  v_issue_date := coalesce(nullif(p_invoice->>'issue_date', '')::date, v_cairo_business_date);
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
    v_quote.client_id, v_contract_id, v_project_id, v_quote.id,
    pg_catalog.btrim(p_invoice->>'invoice_number'), 'draft', v_quote.currency,
    v_issue_date, v_due_date, v_quote.subtotal, v_quote.discount_amount,
    v_quote.tax_amount, v_quote.total_amount, 0,
    nullif(p_invoice->>'notes', ''), v_actor_uid
  )
  returning id into v_invoice_id;

  perform pg_catalog.set_config('codex.invoice_items_batch_rpc', 'on', true);

  insert into public.client_invoice_items (
    invoice_id, description, quantity, unit_price
  )
  select v_invoice_id, qi.description, qi.quantity, qi.unit_price
    from public.sales_quotation_items qi
   where qi.quotation_id = p_quotation_id;

  select coalesce(pg_catalog.sum(line_total), 0)::numeric(14,2)
    into v_subtotal
    from public.client_invoice_items
   where invoice_id = v_invoice_id;

  update public.client_invoices
     set subtotal = v_subtotal,
         total_amount = v_subtotal - discount_amount + tax_amount,
         updated_at = pg_catalog.now()
   where id = v_invoice_id;

  perform pg_catalog.set_config('codex.invoice_items_batch_rpc', 'off', true);

  return v_invoice_id;
end;
$function$;

revoke all on function public.create_codex_invoice_from_quotation(uuid,jsonb)
  from public, anon;
grant execute on function public.create_codex_invoice_from_quotation(uuid,jsonb)
  to authenticated;

do $verification$
declare
  v_reconcile text;
  v_direct text;
  v_quote text;
begin
  select pg_catalog.pg_get_functiondef(
    'private.reconcile_draft_invoice_totals_from_items()'::regprocedure
  ) into v_reconcile;
  select pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice(jsonb,jsonb)'::regprocedure
  ) into v_direct;
  select pg_catalog.pg_get_functiondef(
    'public.create_codex_invoice_from_quotation(uuid,jsonb)'::regprocedure
  ) into v_quote;

  if position('codex.invoice_items_batch_rpc' in v_reconcile) = 0
     or position('sum(line_total)' in v_reconcile) = 0 then
    raise exception 'Invoice item reconciliation is missing batch protection or rounded totals';
  end if;

  if position('codex.invoice_items_batch_rpc' in v_direct) = 0
     or position('codex.invoice_items_batch_rpc' in v_quote) = 0
     or position('sum(line_total)' in v_direct) = 0
     or position('sum(line_total)' in v_quote) = 0 then
    raise exception 'Atomic invoice RPCs are missing batch reconciliation';
  end if;

  if has_function_privilege('anon','public.create_codex_invoice(jsonb,jsonb)','EXECUTE')
     or has_function_privilege('anon','public.create_codex_invoice_from_quotation(uuid,jsonb)','EXECUTE') then
    raise exception 'Anonymous invoice creation must remain revoked';
  end if;
end;
$verification$;

commit;
