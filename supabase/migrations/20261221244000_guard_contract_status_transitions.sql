-- Enforce a one-way contract lifecycle; expired and terminated contracts are terminal.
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
    (old.status = 'draft' and new.status in ('pending_signature', 'terminated'))
    or (old.status = 'pending_signature' and new.status in ('draft', 'active', 'terminated'))
    or (old.status = 'active' and new.status in ('expired', 'terminated'))
  ) then
    raise exception 'Invalid contract status transition: % -> %', old.status, new.status
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_codex_contract_status_transition()
  from public, anon, authenticated;

drop trigger if exists codex_contract_status_transition_guard
  on public.client_contracts;
create trigger codex_contract_status_transition_guard
before update of status on public.client_contracts
for each row
execute function private.guard_codex_contract_status_transition();

do $verification$
begin
  if not exists (
    select 1
      from pg_catalog.pg_trigger t
      join pg_catalog.pg_class c on c.oid = t.tgrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where t.tgname = 'codex_contract_status_transition_guard'
       and n.nspname = 'public'
       and c.relname = 'client_contracts'
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Contract status transition guard is missing or disabled';
  end if;
end;
$verification$;
