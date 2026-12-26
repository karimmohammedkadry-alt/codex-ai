-- Trigger functions are invoked by PostgreSQL triggers, not directly by API clients.
-- Remove unnecessary direct EXECUTE grants while preserving attached triggers.

begin;

revoke all on function public.guard_employee_attendance_self_insert()
  from public, anon, authenticated;
revoke all on function public.guard_employee_attendance_self_update()
  from public, anon, authenticated;

do $verification$
begin
  if has_function_privilege('anon', 'public.guard_employee_attendance_self_insert()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.guard_employee_attendance_self_insert()', 'EXECUTE')
     or has_function_privilege('anon', 'public.guard_employee_attendance_self_update()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.guard_employee_attendance_self_update()', 'EXECUTE') then
    raise exception 'Attendance trigger functions remain directly executable';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_trigger
     where tgrelid = 'public.employee_attendance'::regclass
       and tgname = 'employee_attendance_guard_self_insert'
       and not tgisinternal
  ) or not exists (
    select 1 from pg_catalog.pg_trigger
     where tgrelid = 'public.employee_attendance'::regclass
       and tgname = 'employee_attendance_guard_self_update'
       and not tgisinternal
  ) then
    raise exception 'Expected attendance triggers are missing';
  end if;
end;
$verification$;

commit;
