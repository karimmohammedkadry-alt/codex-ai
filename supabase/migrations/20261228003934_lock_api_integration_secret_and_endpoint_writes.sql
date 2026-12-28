-- Keep API integration credentials and their destinations server-managed.
-- Authenticated managers may only update the status fields exposed by the UI.
begin;

revoke insert, update on table public.api_integrations
  from public, anon, authenticated;

grant insert (
  provider_key,
  display_name,
  connection_status,
  secret_reference,
  public_config,
  created_by_uid
) on table public.api_integrations to authenticated;

grant update (
  connection_status,
  last_error,
  updated_at
) on table public.api_integrations to authenticated;

-- Older deployed clients still send secret_reference: null on INSERT.
-- Permit that null field for compatibility, but never let a client choose a Vault reference.
create or replace function private.guard_codex_api_integration_secret_reference()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if auth.role() = 'authenticated'
     and new.secret_reference is not null then
    raise exception 'Integration credentials must be stored by the server'
      using errcode = '42501';
  end if;
  return new;
end;
$function$;

revoke all on function private.guard_codex_api_integration_secret_reference()
  from public, anon, authenticated;

drop trigger if exists codex_api_integration_secret_reference_guard
  on public.api_integrations;
create trigger codex_api_integration_secret_reference_guard
  before insert or update of secret_reference on public.api_integrations
  for each row
  execute function private.guard_codex_api_integration_secret_reference();

do $verification$
begin
  if has_column_privilege(
       'authenticated', 'public.api_integrations', 'secret_reference', 'UPDATE'
     )
     or has_column_privilege(
       'authenticated', 'public.api_integrations', 'public_config', 'UPDATE'
     ) then
    raise exception 'Authenticated users must not write API integration secret references or endpoint configuration';
  end if;

  if not has_column_privilege(
       'authenticated', 'public.api_integrations', 'secret_reference', 'INSERT'
     )
     or not has_column_privilege(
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
