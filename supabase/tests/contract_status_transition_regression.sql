-- Static regression coverage for contract lifecycle transitions.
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
     where t.tgname = 'codex_contract_status_transition_guard'
       and n.nspname = 'public'
       and c.relname = 'client_contracts'
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Expected enabled contract status transition guard';
  end if;

  v_definition := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_codex_contract_status_transition()'::pg_catalog.regprocedure
  ));

  if pg_catalog.strpos(v_definition, 'draft') = 0
     or pg_catalog.strpos(v_definition, 'pending_signature') = 0
     or pg_catalog.strpos(v_definition, 'active') = 0
     or pg_catalog.strpos(v_definition, 'expired') = 0
     or pg_catalog.strpos(v_definition, 'terminated') = 0
     or pg_catalog.strpos(v_definition, 'invalid contract status transition') = 0 then
    raise exception 'Contract lifecycle transition guard is incomplete';
  end if;
end;
$$;

rollback;
