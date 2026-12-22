-- Monthly attendance closeout and manager review workflow.
-- Source-only migration; do not apply to Production without explicit approval.

begin;

insert into public.permissions(permission_key, description)
values ('attendance.review', 'Review and approve monthly employee attendance closeouts')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
values
  ('owner', 'attendance.review', true),
  ('admin', 'attendance.review', true)
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;

create table if not exists public.attendance_period_approvals (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid) on delete restrict,
  period_start date not null,
  period_end date not null,
  present_days integer not null default 0,
  late_days integer not null default 0,
  absent_days integer not null default 0,
  excused_days integer not null default 0,
  worked_minutes integer not null default 0,
  status text not null default 'pending',
  submitted_by_uid text not null references public.app_users(firebase_uid) on delete restrict,
  submitted_at timestamptz not null default now(),
  reviewed_by_uid text null references public.app_users(firebase_uid) on delete restrict,
  reviewed_at timestamptz null,
  review_comment text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint attendance_period_approvals_period_check
    check (period_end >= period_start),
  constraint attendance_period_approvals_month_check
    check (
      period_start = date_trunc('month', period_start)::date
      and period_end = (period_start + interval '1 month - 1 day')::date
    ),
  constraint attendance_period_approvals_counts_check
    check (present_days >= 0 and late_days >= 0 and absent_days >= 0 and excused_days >= 0 and worked_minutes >= 0),
  constraint attendance_period_approvals_status_check
    check (status in ('pending', 'approved', 'rejected')),
  constraint attendance_period_approvals_review_fields_check
    check (
      (status = 'pending' and reviewed_by_uid is null and reviewed_at is null)
      or
      (status in ('approved', 'rejected') and reviewed_by_uid is not null and reviewed_at is not null)
    ),
  constraint attendance_period_approvals_employee_period_key
    unique (employee_uid, period_start, period_end)
);

create index if not exists attendance_period_approvals_status_period_idx
  on public.attendance_period_approvals(status, period_start desc, submitted_at desc);

alter table public.attendance_period_approvals enable row level security;

drop policy if exists attendance_period_approvals_read on public.attendance_period_approvals;
create policy attendance_period_approvals_read
on public.attendance_period_approvals
for select to authenticated
using (
  employee_uid = private.current_firebase_uid()
  or private.has_codex_permission('attendance.view_all')
  or private.has_codex_permission('attendance.manage')
);

revoke all on public.attendance_period_approvals from anon, authenticated;
grant select on public.attendance_period_approvals to authenticated;

create or replace function public.submit_attendance_period(
  p_employee_uid text,
  p_period_start date,
  p_period_end date
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_present integer;
  v_late integer;
  v_absent integer;
  v_excused integer;
  v_worked integer;
  v_id uuid;
begin
  if not private.has_codex_permission('attendance.manage') then
    raise exception 'attendance.manage permission is required';
  end if;
  if p_employee_uid is null or btrim(p_employee_uid) = ''
     or p_period_start is null or p_period_end is null
     or p_period_start <> pg_catalog.date_trunc('month', p_period_start)::date
     or p_period_end <> (p_period_start + interval '1 month - 1 day')::date then
    raise exception 'A complete calendar month and employee are required';
  end if;
  if not exists (
    select 1 from public.app_users
     where firebase_uid = p_employee_uid and is_active = true
  ) then
    raise exception 'Active employee was not found';
  end if;

  select
    count(distinct work_date) filter (where status in ('present', 'late'))::integer,
    count(distinct work_date) filter (where status = 'late')::integer,
    count(distinct work_date) filter (where status = 'absent')::integer,
    count(distinct work_date) filter (where status = 'excused')::integer,
    coalesce(sum(
      case when check_out_at is not null
        then greatest(0, pg_catalog.floor(extract(epoch from (check_out_at - check_in_at)) / 60))
        else 0
      end
    ), 0)::integer
  into v_present, v_late, v_absent, v_excused, v_worked
  from public.employee_attendance
  where employee_uid = p_employee_uid
    and work_date >= p_period_start
    and work_date <= p_period_end;

  if coalesce(v_present, 0) + coalesce(v_absent, 0) + coalesce(v_excused, 0) = 0 then
    return null;
  end if;

  insert into public.attendance_period_approvals (
    employee_uid, period_start, period_end, present_days, late_days,
    absent_days, excused_days, worked_minutes, status, submitted_by_uid, submitted_at,
    reviewed_by_uid, reviewed_at, review_comment, updated_at
  ) values (
    p_employee_uid, p_period_start, p_period_end,
    coalesce(v_present, 0), coalesce(v_late, 0), coalesce(v_absent, 0),
    coalesce(v_excused, 0), coalesce(v_worked, 0), 'pending', v_actor_uid, pg_catalog.clock_timestamp(),
    null, null, null, pg_catalog.clock_timestamp()
  )
  on conflict (employee_uid, period_start, period_end)
  do update set
    present_days = excluded.present_days,
    late_days = excluded.late_days,
    absent_days = excluded.absent_days,
    excused_days = excluded.excused_days,
    worked_minutes = excluded.worked_minutes,
    status = 'pending',
    submitted_by_uid = excluded.submitted_by_uid,
    submitted_at = excluded.submitted_at,
    reviewed_by_uid = null,
    reviewed_at = null,
    review_comment = null,
    updated_at = pg_catalog.clock_timestamp()
  where public.attendance_period_approvals.status <> 'approved'
  returning id into v_id;

  if v_id is null then
    raise exception 'An approved attendance period is immutable';
  end if;
  return v_id;
end;
$function$;

create or replace function public.review_attendance_period(
  p_approval_id uuid,
  p_decision text,
  p_comment text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_id uuid;
begin
  if not private.has_codex_permission('attendance.review')
     and not private.has_codex_permission('attendance.manage') then
    raise exception 'attendance.review permission is required';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;
  if p_decision = 'rejected' and nullif(btrim(coalesce(p_comment, '')), '') is null then
    raise exception 'A rejection comment is required';
  end if;

  update public.attendance_period_approvals
     set status = p_decision,
         reviewed_by_uid = v_actor_uid,
         reviewed_at = pg_catalog.clock_timestamp(),
         review_comment = nullif(btrim(coalesce(p_comment, '')), ''),
         updated_at = pg_catalog.clock_timestamp()
   where id = p_approval_id
     and status = 'pending'
     and submitted_by_uid <> v_actor_uid
  returning id into v_id;

  if v_id is null then
    raise exception 'Pending attendance approval was not found or was already reviewed';
  end if;
  return v_id;
end;
$function$;

revoke all on function public.submit_attendance_period(text, date, date) from public, anon;
revoke all on function public.review_attendance_period(uuid, text, text) from public, anon;
grant execute on function public.submit_attendance_period(text, date, date) to authenticated;
grant execute on function public.review_attendance_period(uuid, text, text) to authenticated;

commit;
