-- Keep draft invoice header totals synchronized with its editable line items.
-- The existing BEFORE trigger locks the parent invoice and rejects edits after issue/payment.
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

  select count(*), coalesce(pg_catalog.round(sum(quantity * unit_price), 2), 0)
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

drop trigger if exists codex_reconcile_draft_invoice_totals
  on public.client_invoice_items;
create trigger codex_reconcile_draft_invoice_totals
after insert or update or delete on public.client_invoice_items
for each row
execute function private.reconcile_draft_invoice_totals_from_items();

do $verification$
begin
  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where t.tgname = 'codex_reconcile_draft_invoice_totals'
      and n.nspname = 'public' and c.relname = 'client_invoice_items'
      and not t.tgisinternal and t.tgenabled = 'O'
  ) then
    raise exception 'Draft invoice item total reconciliation trigger is missing or disabled';
  end if;
end;
$verification$;
