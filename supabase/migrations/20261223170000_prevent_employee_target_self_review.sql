-- Prevent a manager from reviewing their own employee target progress submission.
-- Also make the submitted evidence immutable and allow only one pending -> final review transition.
create or replace function public.prevent_employee_target_self_review()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if tg_op <> 'UPDATE' then
    return new;
  end if;

  if old.status <> 'pending' then
    raise exception 'Only pending employee target updates can be reviewed';
  end if;

  if new.target_id is distinct from old.target_id
     or new.employee_uid is distinct from old.employee_uid
     or new.submitted_by_uid is distinct from old.submitted_by_uid
     or new.progress_value is distinct from old.progress_value
     or new.note is distinct from old.note
     or new.evidence_url is distinct from old.evidence_url then
    raise exception 'Submitted employee target update details are immutable';
  end if;

  if new.status not in ('approved', 'rejected') then
    raise exception 'A pending employee target update must be approved or rejected';
  end if;

  if new.reviewed_by_uid is distinct from public.current_firebase_uid() then
    raise exception 'Reviewer must match the authenticated CODEX user';
  end if;

  if new.reviewed_by_uid is not distinct from old.submitted_by_uid then
    raise exception 'Users cannot review their own employee target submissions';
  end if;

  if new.reviewed_at is null then
    raise exception 'Review timestamp is required';
  end if;

  return new;
end;
$$;

drop trigger if exists employee_target_updates_prevent_self_review
  on public.employee_target_updates;

create trigger employee_target_updates_prevent_self_review
before update on public.employee_target_updates
for each row
execute function public.prevent_employee_target_self_review();

revoke all on function public.prevent_employee_target_self_review() from public, anon, authenticated, service_role;
