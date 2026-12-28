-- A source quotation on a contract is a commercial lineage link, not a
-- free-form reference. Enforce accepted status and same-client ownership for
-- direct writes as well as the normal conversion RPC; once set, keep the link immutable.

begin;

create or replace function private.guard_codex_contract_source_quotation()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_quote_client_id uuid;
  v_quote_status text;
begin
  if tg_op = 'UPDATE'
     and old.source_quotation_id is not null
     and new.source_quotation_id is distinct from old.source_quotation_id then
    raise exception 'A contract source quotation cannot be replaced or removed'
      using errcode = '23514';
  end if;

  if new.source_quotation_id is null then
    return new;
  end if;

  select q.client_id, q.status
    into v_quote_client_id, v_quote_status
    from public.sales_quotations q
   where q.id = new.source_quotation_id
   for share;

  if not found then
    raise exception 'The contract source quotation does not exist'
      using errcode = '23503';
  end if;

  if v_quote_status <> 'accepted' then
    raise exception 'A contract can only reference an accepted quotation'
      using errcode = '23514';
  end if;

  if v_quote_client_id is distinct from new.client_id then
    raise exception 'The contract and source quotation must belong to the same client'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_codex_contract_source_quotation()
  from public, anon, authenticated;

drop trigger if exists codex_contract_source_quotation_guard
  on public.client_contracts;

create trigger codex_contract_source_quotation_guard
before insert or update of source_quotation_id, client_id
on public.client_contracts
for each row
execute function private.guard_codex_contract_source_quotation();

do $verification$
declare
  v_definition text;
begin
  if not exists (
    select 1
      from pg_catalog.pg_trigger t
     where t.tgname = 'codex_contract_source_quotation_guard'
       and t.tgrelid = 'public.client_contracts'::regclass
       and t.tgfoid = 'private.guard_codex_contract_source_quotation()'::regprocedure
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Contract source quotation guard is missing or disabled';
  end if;

  select pg_catalog.pg_get_functiondef(
    'private.guard_codex_contract_source_quotation()'::regprocedure
  ) into v_definition;

  if position('accepted' in v_definition) = 0
     or position('new.client_id' in v_definition) = 0
     or position('cannot be replaced or removed' in v_definition) = 0 then
    raise exception 'Contract source quotation guard is missing lifecycle or lineage checks';
  end if;

  if has_function_privilege('authenticated',
       'private.guard_codex_contract_source_quotation()', 'EXECUTE') then
    raise exception 'Internal contract lineage guard must not be directly executable';
  end if;
end;
$verification$;

commit;
