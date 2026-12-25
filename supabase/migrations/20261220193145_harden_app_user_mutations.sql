-- Keep app_users mutation behind the audited, invariant-preserving RPCs.
-- User creation remains handled by the trusted codex-create-user Edge Function
-- using service_role. Authenticated clients need read access only.
-- Development branch only; do not apply to Production without explicit approval.

begin;

drop policy if exists users_owner_delete on public.app_users;
drop policy if exists users_owner_insert on public.app_users;
drop policy if exists users_owner_update on public.app_users;

revoke insert, update, delete, truncate, references, trigger
  on table public.app_users
  from public, anon, authenticated;

grant select on table public.app_users to authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.app_users', 'INSERT')
     or has_table_privilege('authenticated', 'public.app_users', 'UPDATE')
     or has_table_privilege('authenticated', 'public.app_users', 'DELETE')
     or has_table_privilege('authenticated', 'public.app_users', 'TRUNCATE') then
    raise exception 'Authenticated clients still have direct app_users mutation privileges';
  end if;

  if exists (
    select 1 from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'app_users'
       and cmd in ('INSERT', 'UPDATE', 'DELETE', 'ALL')
  ) then
    raise exception 'Direct app_users mutation policies remain enabled';
  end if;
end;
$verification$;

commit;
