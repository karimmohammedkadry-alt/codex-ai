-- Static regression coverage for payment reversal identity and balance guards.
begin;

do $$
declare
  v_definition text;
begin
  if not exists (
    select 1
      from pg_catalog.pg_trigger t
      join pg_catalog.pg_class c on c.oid = t.tgrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where t.tgname = 'codex_payment_reversal_integrity_guard'
       and n.nspname = 'public'
       and c.relname = 'client_payment_reversals'
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Expected enabled payment reversal integrity trigger';
  end if;

  v_definition := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_codex_payment_reversal_integrity()'::pg_catalog.regprocedure
  ));

  if pg_catalog.position('v_payment.invoice_id <> new.invoice_id' in v_definition) = 0
     or pg_catalog.position('v_invoice.client_id is distinct from v_payment.client_id' in v_definition) = 0
     or pg_catalog.position('new.currency is distinct from v_payment.currency' in v_definition) = 0
     or pg_catalog.position('v_reserved + new.amount > v_payment.amount' in v_definition) = 0
     or pg_catalog.position('request details are immutable' in v_definition) = 0 then
    raise exception 'Payment reversal identity, currency, amount, or immutability guard is incomplete';
  end if;
end;
$$;

rollback;
