-- Static regression coverage for invoice-linked payment table restrictions.
begin;

do $$
declare
  v_insert text;
  v_update text;
  v_delete text;
begin
  select pg_catalog.upper(coalesce(qual, '')), pg_catalog.upper(coalesce(with_check, ''))
    into v_update, v_insert
    from pg_catalog.pg_policies
   where schemaname = 'public'
     and tablename = 'client_payments'
     and policyname = 'client_payments_update';

  if not found
     or pg_catalog.strpos(v_update, 'INVOICE_ID IS NULL') = 0
     or pg_catalog.strpos(v_insert, 'INVOICE_ID IS NULL') = 0 then
    raise exception 'Invoice-linked payment UPDATE is not restricted';
  end if;

  select pg_catalog.upper(coalesce(with_check, ''))
    into v_insert
    from pg_catalog.pg_policies
   where schemaname = 'public'
     and tablename = 'client_payments'
     and policyname = 'client_payments_insert';

  if not found or pg_catalog.strpos(v_insert, 'INVOICE_ID IS NULL') = 0 then
    raise exception 'Invoice-linked payment INSERT is not restricted';
  end if;

  select pg_catalog.upper(coalesce(qual, ''))
    into v_delete
    from pg_catalog.pg_policies
   where schemaname = 'public'
     and tablename = 'client_payments'
     and policyname = 'client_payments_delete';

  if not found or pg_catalog.strpos(v_delete, 'INVOICE_ID IS NULL') = 0 then
    raise exception 'Invoice-linked payment DELETE is not restricted';
  end if;
end;
$$;

rollback;
