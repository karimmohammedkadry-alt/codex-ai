-- Static regression coverage for invoice identity and issued-item immutability.
begin;

do $$
declare
  v_invoice_guard text;
  v_item_guard text;
begin
  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where t.tgname = 'codex_invoice_integrity_guard'
      and n.nspname = 'public' and c.relname = 'client_invoices'
      and not t.tgisinternal and t.tgenabled = 'O'
  ) then
    raise exception 'Expected enabled invoice integrity guard';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_trigger t
    join pg_catalog.pg_class c on c.oid = t.tgrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where t.tgname = 'codex_invoice_item_mutation_guard'
      and n.nspname = 'public' and c.relname = 'client_invoice_items'
      and not t.tgisinternal and t.tgenabled = 'O'
  ) then
    raise exception 'Expected enabled invoice item mutation guard';
  end if;

  v_invoice_guard := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_codex_invoice_integrity()'::pg_catalog.regprocedure
  ));
  v_item_guard := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_codex_invoice_item_mutation()'::pg_catalog.regprocedure
  ));

  if pg_catalog.strpos(v_invoice_guard, 'invoice and project must belong to the same client') = 0
     or pg_catalog.strpos(v_invoice_guard, 'invoice and contract must belong to the same client') = 0
     or pg_catalog.strpos(v_invoice_guard, 'invoice client and currency must match its quotation') = 0
     or pg_catalog.strpos(v_invoice_guard, 'financial identity cannot change after payments') = 0
     or pg_catalog.strpos(v_item_guard, 'cannot be moved between invoices') = 0
     or pg_catalog.strpos(v_item_guard, 'only change while the invoice is a draft') = 0 then
    raise exception 'Invoice relationship or immutability guards are incomplete';
  end if;
end;
$$;

rollback;
