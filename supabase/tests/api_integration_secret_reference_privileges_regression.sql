-- Regression guard: API integration secrets and destinations are server-managed.
-- Run in the Stage 5 database regression suite after applying migrations.

do $test$
begin
  if has_column_privilege(
       'authenticated', 'public.api_integrations', 'secret_reference', 'INSERT'
     ) then
    raise exception 'authenticated can insert a Vault secret reference';
  end if;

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

  if has_table_privilege('authenticated', 'public.api_integrations', 'INSERT')
     or has_table_privilege('authenticated', 'public.api_integrations', 'UPDATE') then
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
end;
$test$;
