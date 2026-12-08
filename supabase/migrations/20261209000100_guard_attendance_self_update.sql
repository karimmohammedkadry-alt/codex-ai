-- Restrict self-service attendance updates to a single, server-time check-out.
-- Applied to Supabase project oogqvkespiaevnmuvozb on 2026-12-09.

create or replace function public.guard_employee_attendance_self_update()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if public.has_codex_permission('attendance.manage') then
    new.updated_at := now();
    return new;
  end if;

  if auth.uid() is null or old.employee_uid <> auth.uid()::text then
    raise exception 'You may only update your own attendance record';
  end if;

  if (new.id, new.employee_uid, new.work_date, new.check_in_at, new.status, new.source, new.notes, new.created_by_uid, new.created_at)
     is distinct from
     (old.id, old.employee_uid, old.work_date, old.check_in_at, old.status, old.source, old.notes, old.created_by_uid, old.created_at) then
    raise exception 'Employees may only register check-out time';
  end if;

  if old.check_out_at is not null or new.check_out_at is null then
    raise exception 'Attendance check-out can only be recorded once';
  end if;

  if new.check_out_at < now() - interval '5 minutes'
     or new.check_out_at > now() + interval '1 minute' then
    raise exception 'Check-out time must be close to the current server time';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists employee_attendance_guard_self_update on public.employee_attendance;
create trigger employee_attendance_guard_self_update
before update on public.employee_attendance
for each row execute function public.guard_employee_attendance_self_update();
