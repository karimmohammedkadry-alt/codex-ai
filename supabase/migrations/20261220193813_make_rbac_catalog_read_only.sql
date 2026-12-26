-- RBAC catalog tables are read-only to application clients.
-- Role and permission mutations are controlled by migrations and audited RPCs.

begin;

revoke insert, update, delete, truncate, references, trigger
  on table public.roles, public.permissions
from public, anon, authenticated;

grant select on table public.roles, public.permissions to authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.roles', 'INSERT')
     or has_table_privilege('authenticated', 'public.roles', 'UPDATE')
     or has_table_privilege('authenticated', 'public.roles', 'DELETE')
     or has_table_privilege('authenticated', 'public.permissions', 'INSERT')
     or has_table_privilege('authenticated', 'public.permissions', 'UPDATE')
     or has_table_privilege('authenticated', 'public.permissions', 'DELETE') then
    raise exception 'RBAC catalog tables still permit direct authenticated mutations';
  end if;

  if not has_table_privilege('authenticated', 'public.roles', 'SELECT')
     or not has_table_privilege('authenticated', 'public.permissions', 'SELECT') then
    raise exception 'Authenticated RBAC catalog read access was removed unexpectedly';
  end if;
end;
$verification$;

commit;
