create or replace function public.guard_employee_target_update()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.target_id is distinct from old.target_id
     or new.employee_uid is distinct from old.employee_uid
     or new.submitted_by_uid is distinct from old.submitted_by_uid
     or new.progress_value is distinct from old.progress_value
     or new.created_at is distinct from old.created_at then
    raise exception 'Submitted progress identity and quantity cannot be changed';
  end if;
  if old.status <> 'pending' then raise exception 'Reviewed progress entries are immutable'; end if;
  if new.status not in ('approved','rejected') then
    raise exception 'A pending entry can only be approved or rejected';
  end if;
  return new;
end;
$$;

drop trigger if exists employee_target_updates_guard_review on public.employee_target_updates;
create trigger employee_target_updates_guard_review before update
on public.employee_target_updates for each row execute function public.guard_employee_target_update();
