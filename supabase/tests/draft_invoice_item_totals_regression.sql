-- Static regression coverage for draft invoice item/header total reconciliation.
-- Execute only in an explicitly approved isolated database; this file is not run here.
begin;

do $$
declare
  v_function text;
begin
  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where t.tgname = 'codex_reconcile_draft_invoice_totals'
      and n.nspname = 'public' and c.relname = 'client_invoice_items'
      and not t.tgisinternal and t.tgenabled = 'O'
  ) then
    raise exception 'Expected enabled draft invoice totals reconciliation trigger';
  end if;

  v_function := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.reconcile_draft_invoice_totals_from_items()'::pg_catalog.regprocedure
  ));

  if pg_catalog.strpos(v_function, 'sum(quantity * unit_price)') = 0
     or pg_catalog.strpos(v_function, 'total_amount = v_subtotal - v_discount + v_tax') = 0
     or pg_catalog.strpos(v_function, 'an invoice must contain at least one line item') = 0
     or pg_catalog.strpos(v_function, 'only draft invoice totals can be reconciled') = 0 then
    raise exception 'Draft invoice item/header total reconciliation invariants are incomplete';
  end if;
end;
$$;

rollback;
