-- Enforce one non-cancelled invoice per quotation at the database boundary.
-- The RPC already locks the quotation row; this index also protects direct writes
-- and future invoice-creation paths from creating duplicate active invoices.
begin;

do $preflight$
begin
  if exists (
    select 1
      from public.client_invoices
     where quotation_id is not null
       and status <> 'cancelled'
     group by quotation_id
    having count(*) > 1
  ) then
    raise exception 'Cannot enforce one active invoice per quotation: duplicate active invoices already exist';
  end if;
end;
$preflight$;

create unique index if not exists client_invoices_one_active_per_quotation_uidx
  on public.client_invoices (quotation_id)
  where quotation_id is not null
    and status <> 'cancelled';

do $verification$
begin
  if not exists (
    select 1
      from pg_catalog.pg_indexes
     where schemaname = 'public'
       and tablename = 'client_invoices'
       and indexname = 'client_invoices_one_active_per_quotation_uidx'
  ) then
    raise exception 'Active invoice uniqueness index is missing';
  end if;
end;
$verification$;

commit;
