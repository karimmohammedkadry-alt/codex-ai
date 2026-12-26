-- Restrict task dependency table privileges to RLS-governed CRUD.
-- Development branch only. Do not apply to Production without approval.

begin;

revoke all on table public.task_dependencies from public, anon, authenticated;
grant select, insert, update, delete on table public.task_dependencies to authenticated;

do $verification$
begin
  if has_table_privilege('anon', 'public.task_dependencies', 'SELECT')
     or has_table_privilege('anon', 'public.task_dependencies', 'INSERT')
     or has_table_privilege('anon', 'public.task_dependencies', 'UPDATE')
     or has_table_privilege('anon', 'public.task_dependencies', 'DELETE')
     or has_table_privilege('authenticated', 'public.task_dependencies', 'TRUNCATE')
     or has_table_privilege('authenticated', 'public.task_dependencies', 'REFERENCES')
     or has_table_privilege('authenticated', 'public.task_dependencies', 'TRIGGER') then
    raise exception 'Unexpected task_dependencies table privilege remains';
  end if;

  if not has_table_privilege('authenticated', 'public.task_dependencies', 'SELECT')
     or not has_table_privilege('authenticated', 'public.task_dependencies', 'INSERT')
     or not has_table_privilege('authenticated', 'public.task_dependencies', 'UPDATE')
     or not has_table_privilege('authenticated', 'public.task_dependencies', 'DELETE') then
    raise exception 'Required authenticated CRUD privileges are missing';
  end if;
end;
$verification$;

commit;
