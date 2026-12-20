-- Trigger functions are invoked by PostgreSQL triggers, not directly by API clients.
-- Remove unnecessary direct EXECUTE grants while preserving the attached trigger.

begin;

revoke all on function public.guard_employee_attendance_self_insert()
  from public, anon, authenticated;

do $verification$
begin
  if has_function_privilege('anon', 'public.guard_employee_attendance_self_insert()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.guard_employee_attendance_self_insert()', 'EXECUTE') then
    raise exception 'Attendance trigger function remains directly executable';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_trigger
     where tgrelid = 'public.employee_attendance'::regclass
       and tgname = 'employee_attendance_self_insert_guard'
       and not tgisinternal
  ) then
    raise exception 'Expected attendance trigger is missing';
  end if;
end;
$verification$;

commit;
