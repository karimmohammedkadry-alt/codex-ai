-- Enforce unique, normalized contract numbers without rewriting historical records.
-- Empty legacy values remain permitted; duplicates fail preflight for explicit cleanup.
begin;

do $preflight$
begin
  if exists (
    select 1
      from public.client_contracts
     where nullif(pg_catalog.btrim(contract_number), '') is not null
     group by pg_catalog.lower(pg_catalog.btrim(contract_number))
    having count(*) > 1
  ) then
    raise exception 'Cannot enforce unique contract numbers: duplicate normalized values already exist';
  end if;
end;
$preflight$;

create unique index if not exists client_contracts_contract_number_normalized_uidx
  on public.client_contracts (pg_catalog.lower(pg_catalog.btrim(contract_number)))
  where nullif(pg_catalog.btrim(contract_number), '') is not null;

do $verification$
begin
  if not exists (
    select 1
      from pg_catalog.pg_indexes
     where schemaname = 'public'
       and tablename = 'client_contracts'
       and indexname = 'client_contracts_contract_number_normalized_uidx'
  ) then
    raise exception 'Normalized contract number uniqueness index is missing';
  end if;
end;
$verification$;

commit;
