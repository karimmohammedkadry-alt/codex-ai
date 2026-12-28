-- Batch quotation line inserts so a valid total discount is not rejected
-- against a temporary partial subtotal after the first line item.

begin;

create or replace function private.recalculate_sales_quotation_totals_from_items()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_quote_id uuid;
  v_subtotal numeric(14,2);
  v_discount numeric(14,2);
  v_tax numeric(14,2);
begin
  if coalesce(pg_catalog.current_setting('codex.quote_items_batch_rpc', true), 'off') = 'on' then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;

  v_quote_id := case when tg_op = 'DELETE' then old.quotation_id else new.quotation_id end;

  select coalesce(pg_catalog.sum(i.line_total), 0)::numeric(14,2)
    into v_subtotal
    from public.sales_quotation_items i
   where i.quotation_id = v_quote_id;

  select q.discount_amount, q.tax_amount
    into v_discount, v_tax
    from public.sales_quotations q
   where q.id = v_quote_id
   for update;

  if not found then
    raise exception 'The parent quotation does not exist'
      using errcode = '23503';
  end if;

  if v_discount > v_subtotal then
    raise exception 'The quotation discount cannot exceed its updated subtotal'
      using errcode = '23514';
  end if;

  perform pg_catalog.set_config('codex.quote_items_recalc', 'on', true);

  update public.sales_quotations
     set subtotal = v_subtotal,
         total_amount = v_subtotal - v_discount + v_tax,
         updated_at = pg_catalog.now()
   where id = v_quote_id;

  perform pg_catalog.set_config('codex.quote_items_recalc', 'off', true);

  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$;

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

  perform pg_catalog.set_config('codex.quote_items_batch_rpc', 'on', true);

  insert into public.sales_quotation_items (
    quotation_id, description, quantity, unit_price
  )
  select
    v_quote_id, pg_catalog.btrim(i.description), i.quantity, i.unit_price
  from pg_catalog.jsonb_to_recordset(p_items)
    as i(description text, quantity numeric, unit_price numeric);

  select coalesce(pg_catalog.sum(line_total), 0)::numeric(14,2)
    into v_subtotal
    from public.sales_quotation_items
   where quotation_id = v_quote_id;

  update public.sales_quotations
     set subtotal = v_subtotal,
         total_amount = v_subtotal - discount_amount + tax_amount,
         updated_at = pg_catalog.now()
   where id = v_quote_id;

  perform pg_catalog.set_config('codex.quote_items_batch_rpc', 'off', true);

  return v_quote_id;
end;
$function$;

revoke all on function public.create_codex_sales_quotation(jsonb,jsonb)
  from public, anon;
grant execute on function public.create_codex_sales_quotation(jsonb,jsonb)
  to authenticated;

do $verification$
declare
  v_reconcile text;
  v_create text;
begin
  select pg_catalog.pg_get_functiondef(
    'private.recalculate_sales_quotation_totals_from_items()'::regprocedure
  ) into v_reconcile;
  select pg_catalog.pg_get_functiondef(
    'public.create_codex_sales_quotation(jsonb,jsonb)'::regprocedure
  ) into v_create;

  if position('codex.quote_items_batch_rpc' in v_reconcile) = 0
     or position('sum(i.line_total)' in v_reconcile) = 0 then
    raise exception 'Quotation line reconciliation is missing batch protection or rounded line totals';
  end if;

  if position('codex.quote_items_batch_rpc' in v_create) = 0
     or position('sum(line_total)' in v_create) = 0
     or position('sales.create_own' in v_create) = 0 then
    raise exception 'Atomic quotation creation is missing batch handling or own-sales permission';
  end if;

  if has_function_privilege('anon',
       'public.create_codex_sales_quotation(jsonb,jsonb)', 'EXECUTE') then
    raise exception 'Anonymous quotation creation must remain revoked';
  end if;
end;
$verification$;

commit;
