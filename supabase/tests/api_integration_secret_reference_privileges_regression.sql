-- Regression guard: API integration credentials and endpoints are server-managed.
-- The secret_reference INSERT grant remains only for compatibility with deployed clients
-- that submit NULL; the trigger rejects every non-NULL client-supplied Vault reference.

do $test$
declare
  v_guard_definition text;
begin
  if has_column_privilege(
       'authenticated', 'public.api_integrations', 'secret_reference', 'UPDATE'
     ) then
    raise exception 'authenticated can replace a Vault secret reference';
  end if;

  if has_column_privilege(
       'authenticated', 'public.api_integrations', 'public_config', 'UPDATE'
     ) then
    raise exception 'authenticated can redirect a stored integration credential';
  end if;

  if not has_column_privilege(
       'authenticated', 'public.api_integrations', 'secret_reference', 'INSERT'
     ) then
    raise exception 'deployed clients cannot insert NULL secret_reference for compatibility';
  end if;

  if has_table_privilege('authenticated','public.api_integrations','INSERT')
     or has_table_privilege('authenticated','public.api_integrations','UPDATE') then
    raise exception 'authenticated retains table-wide integration write access';
  end if;

  if not has_column_privilege(
       'authenticated', 'public.api_integrations', 'public_config', 'INSERT'
     )
     or not has_column_privilege(
       'authenticated', 'public.api_integrations', 'connection_status', 'UPDATE'
     ) then
    raise exception 'expected integration UI column permissions are missing';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.api_integrations'::regclass
      and tgname='codex_api_integration_secret_reference_guard'
      and not tgisinternal and tgenabled='O'
  ) then
    raise exception 'API integration secret-reference guard trigger is missing or disabled';
  end if;

  select pg_get_functiondef(
    'private.guard_codex_api_integration_secret_reference()'::regprocedure
  ) into v_guard_definition;

  if position('auth.role()' in lower(v_guard_definition)) = 0
     or position('new.secret_reference is not null' in lower(v_guard_definition)) = 0 then
    raise exception 'API integration guard does not reject non-NULL client-supplied Vault references';
  end if;
end;
$test$;
