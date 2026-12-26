-- Atomic creation of standalone invoices and their line items.
-- SECURITY INVOKER preserves the caller's table grants and RLS policies.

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

  select pg_catalog.round(pg_catalog.sum(i.quantity * i.unit_price), 2)
    into v_subtotal
    from pg_catalog.jsonb_to_recordset(p_items)
      as i(description text, quantity numeric, unit_price numeric);

  v_discount := coalesce(nullif(p_invoice->>'discount_amount', '')::numeric, 0);
  v_tax := coalesce(nullif(p_invoice->>'tax_amount', '')::numeric, 0);
  v_issue_date := coalesce(nullif(p_invoice->>'issue_date', '')::date, current_date);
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

revoke all on function public.create_codex_invoice(jsonb, jsonb) from public, anon;
grant execute on function public.create_codex_invoice(jsonb, jsonb) to authenticated;
