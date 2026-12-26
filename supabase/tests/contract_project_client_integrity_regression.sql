-- Static regression coverage for contract-to-project client integrity.
begin;

do $$
declare
  v_conversion text;
  v_contract_guard text;
  v_project_guard text;
begin
  if not exists (
    select 1 from pg_catalog.pg_attribute
     where attrelid = 'public.projects'::pg_catalog.regclass
       and attname = 'client_id'
       and not attisdropped
  ) then
    raise exception 'Expected projects.client_id';
  end if;

  if not exists (
    select 1
      from pg_catalog.pg_trigger t
      join pg_catalog.pg_class c on c.oid = t.tgrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where t.tgname = 'codex_contract_project_client_guard'
       and n.nspname = 'public'
       and c.relname = 'client_contracts'
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Expected enabled contract/project client guard';
  end if;

  v_conversion := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'public.create_project_from_contract(uuid)'::pg_catalog.regprocedure
  ));
  v_contract_guard := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_codex_contract_project_client()'::pg_catalog.regprocedure
  ));
  v_project_guard := pg_catalog.lower(pg_catalog.pg_get_functiondef(
    'private.guard_codex_project_client_change()'::pg_catalog.regprocedure
  ));

  if pg_catalog.strpos(v_conversion, 'client_id') = 0
     or pg_catalog.strpos(v_conversion, 'for update') = 0
     or pg_catalog.strpos(v_conversion, 'c.project_id is not null') = 0
     or pg_catalog.strpos(v_contract_guard, 'new.client_id') = 0
     or pg_catalog.strpos(v_project_guard, 'linked contracts') = 0 then
    raise exception 'Contract-to-project ownership or duplicate conversion guards are incomplete';
  end if;
end;
$$;

rollback;
