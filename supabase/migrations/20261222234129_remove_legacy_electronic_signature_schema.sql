-- Electronic signatures are out of CODEX product scope.
-- The legacy signature tables were verified empty with no remaining application,
-- RPC, or view references before removal.
begin;

drop table if exists public.contract_signature_events;
drop table if exists public.contract_signatures;

delete from public.permissions
 where permission_key in ('signatures.view', 'signatures.manage');

alter table public.client_contracts
  drop constraint if exists client_contracts_status_check;
alter table public.client_contracts
  add constraint client_contracts_status_check
  check (status = any (array['draft','pending_review','active','expired','terminated']::text[]));

create or replace function private.guard_codex_contract_status_transition()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if new.status is not distinct from old.status then
    return new;
  end if;

  if not (
    (old.status = 'draft' and new.status in ('pending_review', 'terminated'))
    or (old.status = 'pending_review' and new.status in ('draft', 'active', 'terminated'))
    or (old.status = 'active' and new.status in ('expired', 'terminated'))
  ) then
    raise exception 'Invalid contract status transition: % -> %', old.status, new.status
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

do $verification$
begin
  if to_regclass('public.contract_signatures') is not null
     or to_regclass('public.contract_signature_events') is not null then
    raise exception 'Legacy electronic signature tables still exist';
  end if;
  if exists (
    select 1 from public.permissions
     where permission_key in ('signatures.view','signatures.manage')
  ) then
    raise exception 'Legacy electronic signature permissions still exist';
  end if;
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.client_contracts'::regclass
       and conname = 'client_contracts_status_check'
       and pg_get_constraintdef(oid) like '%pending_review%'
       and pg_get_constraintdef(oid) not like '%pending_signature%'
  ) then
    raise exception 'Contract review status constraint was not updated';
  end if;
end;
$verification$;

commit;
