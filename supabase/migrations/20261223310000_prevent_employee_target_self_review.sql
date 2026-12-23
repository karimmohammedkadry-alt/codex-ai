-- Enforce separation of duties for employee progress approvals at the database boundary.
create or replace function public.guard_employee_target_update()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
  v_actor_uid text := public.current_firebase_uid();
begin
  if new.target_id is distinct from old.target_id
     or new.employee_uid is distinct from old.employee_uid
     or new.submitted_by_uid is distinct from old.submitted_by_uid
     or new.progress_value is distinct from old.progress_value
     or new.created_at is distinct from old.created_at then
    raise exception 'Submitted progress identity and quantity cannot be changed'
      using errcode = '42501';
  end if;

  if old.status <> 'pending' then
    raise exception 'Reviewed progress entries are immutable'
      using errcode = '55000';
  end if;

  if new.status not in ('approved', 'rejected') then
    raise exception 'A pending entry can only be approved or rejected'
      using errcode = '22023';
  end if;

  if v_actor_uid is null
     or not public.is_active_codex_user()
     or new.reviewed_by_uid is distinct from v_actor_uid
     or new.reviewed_at is null then
    raise exception 'A valid active reviewer identity and timestamp are required'
      using errcode = '42501';
  end if;

  if new.submitted_by_uid is not distinct from v_actor_uid then
    raise exception 'The submitter cannot review their own progress update'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;
