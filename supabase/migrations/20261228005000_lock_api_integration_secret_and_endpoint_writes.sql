-- Keep API integration credentials and their destinations server-managed.
-- Authenticated managers may only update the status fields exposed by the UI.
begin;

revoke insert, update on table public.api_integrations
  from public, anon, authenticated;

grant insert (
  provider_key,
  display_name,
  connection_status,
  public_config,
  created_by_uid
) on table public.api_integrations to authenticated;

grant update (
  connection_status,
  last_error,
  updated_at
) on table public.api_integrations to authenticated;

do $verification$
begin
  if has_column_privilege(
       'authenticated', 'public.api_integrations', 'secret_reference', 'INSERT'
     )
     or has_column_privilege(
       'authenticated', 'public.api_integrations', 'secret_reference', 'UPDATE'
     )
     or has_column_privilege(
       'authenticated', 'public.api_integrations', 'public_config', 'UPDATE'
     ) then
    raise exception 'Authenticated users must not write API integration secret references or endpoint configuration';
  end if;

  if not has_column_privilege(
       'authenticated', 'public.api_integrations', 'public_config', 'INSERT'
     )
     or not has_column_privilege(
       'authenticated', 'public.api_integrations', 'connection_status', 'UPDATE'
     )
     or not has_column_privilege(
       'authenticated', 'public.api_integrations', 'last_error', 'UPDATE'
     )
     or not has_column_privilege(
       'authenticated', 'public.api_integrations', 'updated_at', 'UPDATE'
     ) then
    raise exception 'API integration UI column grants are incomplete';
  end if;

  if has_table_privilege('authenticated', 'public.api_integrations', 'INSERT')
     or has_table_privilege('authenticated', 'public.api_integrations', 'UPDATE') then
    raise exception 'Authenticated role unexpectedly retains table-wide write privileges';
  end if;
end;
$verification$;

commit;
