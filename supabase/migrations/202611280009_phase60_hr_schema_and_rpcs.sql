-- CODEX Phase 60 — HR schema, RLS, and trusted RPC boundary.
-- Branch-only migration. Do not apply to Production without explicit approval.
-- All HR employees are existing active Member accounts in public.app_users.
-- No payroll, salary, payslip, payment, or leave-balance objects are introduced.

begin;

-- 1) HR permission catalogue. Permissions gate actions; they never widen row scope.
-- Immutable validator used by the weekly schedule CHECK constraint.
create or replace function public.hr_is_valid_weekly_minutes(p_minutes jsonb)
returns boolean
language sql immutable
set search_path = pg_catalog, public
as $
  select coalesce(
    jsonb_typeof(p_minutes) = 'object'
    and jsonb_object_length(p_minutes) = 7
    and p_minutes ?& array[
      'monday','tuesday','wednesday','thursday','friday','saturday','sunday'
    ]
    and (
      select bool_and(
        value = 'null'::jsonb
        or (
          jsonb_typeof(value) = 'number'
          and (value #>> '{}') ~ '^[0-9]+insert into public.permissions(permission_key, description) values
  ('hr.employees.view', 'عرض الموظفين ضمن نطاق HR المسموح'),
  ('hr.employees.manage', 'إدارة بيانات الموظفين'),
  ('hr.assignments.manage', 'إدارة تعيين الموظفين للمسؤولين'),
  ('hr.schedules.view', 'عرض جداول ساعات العمل'),
  ('hr.schedules.manage', 'إدارة أهداف ساعات العمل الأسبوعية'),
  ('hr.attendance.view', 'عرض سجلات الحضور ضمن النطاق'),
  ('hr.attendance.self_record', 'تسجيل الموظف حضوره وانصرافه'),
  ('hr.attendance.correction_request', 'طلب تصحيح حدث حضور'),
  ('hr.attendance.correction_review', 'مراجعة طلبات تصحيح الحضور'),
  ('hr.leave.view', 'عرض سجلات الإجازات ضمن النطاق'),
  ('hr.leave.request', 'تقديم طلب إجازة'),
  ('hr.leave.types.manage', 'إدارة أنواع الإجازات'),
  ('hr.leave.review', 'اعتماد أو رفض طلبات الإجازات')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
select r.role_key, p.permission_key,
  case
    when r.role_key = 'owner' then true
    when r.role_key = 'admin' then p.permission_key in (
      'hr.employees.view',
      'hr.schedules.view',
      'hr.attendance.view',
      'hr.attendance.correction_review',
      'hr.leave.view'
    )
    when r.role_key = 'member' then p.permission_key in (
      'hr.schedules.view',
      'hr.attendance.view',
      'hr.attendance.self_record',
      'hr.attendance.correction_request',
      'hr.leave.view',
      'hr.leave.request'
    )
    else false
  end
from public.roles r
cross join public.permissions p
where p.permission_key like 'hr.%'
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;

-- 2) Explicit, many-to-many Admin/employee assignment history.
create table if not exists public.hr_admin_employee_assignments (
  id uuid primary key default gen_random_uuid(),
  admin_uid text not null references public.app_users(firebase_uid),
  employee_uid text not null references public.app_users(firebase_uid),
  assigned_by_uid text not null references public.app_users(firebase_uid),
  assigned_at timestamptz not null default clock_timestamp(),
  revoked_at timestamptz,
  check (admin_uid <> employee_uid),
  check (revoked_at is null or revoked_at >= assigned_at)
);
create unique index if not exists uq_hr_active_admin_employee
  on public.hr_admin_employee_assignments(admin_uid, employee_uid)
  where revoked_at is null;
create index if not exists idx_hr_assignment_employee
  on public.hr_admin_employee_assignments(employee_uid, admin_uid)
  where revoked_at is null;
create index if not exists idx_hr_assignment_admin
  on public.hr_admin_employee_assignments(admin_uid, assigned_at desc);

-- 3) Effective-dated weekly required work duration. Null weekday means rest day.
-- Multiple versions on the same Cairo date are retained; latest created version wins.
create table if not exists public.hr_work_schedule_versions (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  effective_from date not null,
  required_minutes_by_weekday jsonb not null,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  check (public.hr_is_valid_weekly_minutes(required_minutes_by_weekday))
);
create index if not exists idx_hr_schedule_effective
  on public.hr_work_schedule_versions(employee_uid, effective_from desc, created_at desc);

-- 4) Immutable trusted attendance event stream.
create table if not exists public.hr_attendance_events (
  id uuid primary key default gen_random_uuid(),
  event_order bigint generated always as identity unique,
  employee_uid text not null references public.app_users(firebase_uid),
  event_type text not null check (event_type in ('check_in','check_out')),
  occurred_at timestamptz not null default clock_timestamp(),
  created_by_uid text not null references public.app_users(firebase_uid),
  check (created_by_uid = employee_uid)
);
create index if not exists idx_hr_attendance_employee_order
  on public.hr_attendance_events(employee_uid, event_order desc);
create index if not exists idx_hr_attendance_employee_time
  on public.hr_attendance_events(employee_uid, occurred_at desc);

-- 5) Correction requests are separate from original immutable attendance events.
create table if not exists public.hr_attendance_correction_requests (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  attendance_event_id uuid not null references public.hr_attendance_events(id),
  requested_event_type text not null check (requested_event_type in ('check_in','check_out')),
  requested_occurred_at timestamptz not null,
  reason text not null check (length(trim(reason)) > 0),
  decision text not null default 'pending'
    check (decision in ('pending','approved','rejected')),
  submitted_at timestamptz not null default clock_timestamp(),
  reviewed_at timestamptz,
  reviewed_by_uid text references public.app_users(firebase_uid),
  review_reason text,
  check (
    (decision = 'pending' and reviewed_at is null and reviewed_by_uid is null)
    or
    (decision <> 'pending' and reviewed_at is not null
      and reviewed_by_uid is not null and length(trim(coalesce(review_reason,''))) > 0)
  )
);
create unique index if not exists uq_hr_pending_correction_per_event
  on public.hr_attendance_correction_requests(attendance_event_id)
  where decision = 'pending';
create index if not exists idx_hr_correction_employee
  on public.hr_attendance_correction_requests(employee_uid, submitted_at desc);
create index if not exists idx_hr_correction_review_queue
  on public.hr_attendance_correction_requests(decision, submitted_at)
  where decision = 'pending';

create table if not exists public.hr_attendance_event_corrections (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique
    references public.hr_attendance_correction_requests(id),
  attendance_event_id uuid not null
    references public.hr_attendance_events(id),
  previous_event_type text not null check (previous_event_type in ('check_in','check_out')),
  previous_occurred_at timestamptz not null,
  applied_event_type text not null check (applied_event_type in ('check_in','check_out')),
  applied_occurred_at timestamptz not null,
  applied_by_uid text not null references public.app_users(firebase_uid),
  applied_at timestamptz not null default clock_timestamp()
);
create index if not exists idx_hr_applied_corrections_event
  on public.hr_attendance_event_corrections(attendance_event_id, applied_at desc);

-- Effective timeline preserves originals and overlays the latest approved correction.
create or replace view public.hr_attendance_effective_events
with (security_invoker = true)
as
select
  e.id,
  e.event_order,
  e.employee_uid,
  coalesce(c.applied_event_type, e.event_type) as event_type,
  coalesce(c.applied_occurred_at, e.occurred_at) as occurred_at,
  e.occurred_at as original_occurred_at,
  (c.id is not null) as is_corrected
from public.hr_attendance_events e
left join lateral (
  select c1.id, c1.applied_event_type, c1.applied_occurred_at
  from public.hr_attendance_event_corrections c1
  where c1.attendance_event_id = e.id
  order by c1.applied_at desc
  limit 1
) c on true;

-- Open periods stay open; 12 elapsed hours only sets a review flag.
create or replace view public.hr_attendance_periods
with (security_invoker = true)
as
with ordered as (
  select
    e.*,
    lead(e.event_type) over (
      partition by e.employee_uid order by e.occurred_at, e.event_order
    ) as next_event_type,
    lead(e.occurred_at) over (
      partition by e.employee_uid order by e.occurred_at, e.event_order
    ) as next_occurred_at,
    lead(e.id) over (
      partition by e.employee_uid order by e.occurred_at, e.event_order
    ) as next_event_id
  from public.hr_attendance_effective_events e
)
select
  id as check_in_event_id,
  employee_uid,
  occurred_at as check_in_at,
  next_event_id as check_out_event_id,
  next_occurred_at as check_out_at,
  case when next_event_type = 'check_out'
    then extract(epoch from (next_occurred_at - occurred_at))::bigint
    else null end as worked_seconds,
  (next_event_type is distinct from 'check_out') as is_open,
  (next_event_type is distinct from 'check_out'
    and clock_timestamp() - occurred_at >= interval '12 hours') as needs_management_review
from ordered
where event_type = 'check_in';

-- 6) Owner-configured leave catalogue. All leave is unpaid; no balance exists.
create table if not exists public.hr_leave_types (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  description text,
  is_active boolean not null default true,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);
create unique index if not exists uq_hr_leave_type_name
  on public.hr_leave_types(lower(name));
create index if not exists idx_hr_leave_types_active
  on public.hr_leave_types(is_active, name);

create table if not exists public.hr_leave_requests (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  leave_type_id uuid not null references public.hr_leave_types(id),
  leave_type_name_snapshot text not null,
  period_kind text not null check (period_kind in ('full_days','hourly')),
  start_date date not null,
  end_date date not null,
  start_minute_of_day integer,
  end_minute_of_day integer,
  reason text not null check (length(trim(reason)) > 0),
  decision text not null default 'pending'
    check (decision in ('pending','approved','rejected')),
  submitted_at timestamptz not null default clock_timestamp(),
  reviewed_at timestamptz,
  reviewed_by_uid text references public.app_users(firebase_uid),
  review_reason text,
  check (end_date >= start_date),
  check (
    (period_kind = 'full_days'
      and start_minute_of_day is null and end_minute_of_day is null)
    or
    (period_kind = 'hourly'
      and start_date = end_date
      and start_minute_of_day between 0 and 1439
      and end_minute_of_day between 1 and 1440
      and start_minute_of_day < end_minute_of_day)
  ),
  check (
    (decision = 'pending' and reviewed_at is null and reviewed_by_uid is null)
    or
    (decision <> 'pending' and reviewed_at is not null
      and reviewed_by_uid is not null and length(trim(coalesce(review_reason,''))) > 0)
  )
);
create index if not exists idx_hr_leave_employee_history
  on public.hr_leave_requests(employee_uid, submitted_at desc);
create index if not exists idx_hr_leave_review_queue
  on public.hr_leave_requests(decision, submitted_at)
  where decision = 'pending';

-- 7) Narrow helper functions. SECURITY DEFINER is used only to evaluate assignment
-- scope without recursive RLS; callers cannot supply an actor UID.
create or replace function public.hr_can_view_employee(p_employee_uid text)
returns boolean
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.current_firebase_uid();
  v_role text := public.current_codex_role_key();
begin
  if v_actor is null or p_employee_uid is null then return false; end if;
  if v_role = 'owner' then return true; end if;
  if v_role = 'member' then return v_actor = p_employee_uid; end if;
  if v_role = 'admin' then
    return exists (
      select 1 from public.hr_admin_employee_assignments a
      where a.admin_uid = v_actor
        and a.employee_uid = p_employee_uid
        and a.revoked_at is null
    );
  end if;
  return false;
end
$$;
revoke all on function public.hr_can_view_employee(text) from public, anon;
grant execute on function public.hr_can_view_employee(text) to authenticated;

-- The view owner can read the correction overlay, but the explicit helper
-- restricts every returned event to the caller's approved HR row scope. Only the
-- effective event is exposed; correction request/reviewer details remain private.
create or replace view public.hr_attendance_effective_events
with (security_invoker = false)
as
select
  e.id,
  e.event_order,
  e.employee_uid,
  coalesce(c.applied_event_type, e.event_type) as event_type,
  coalesce(c.applied_occurred_at, e.occurred_at) as occurred_at,
  e.occurred_at as original_occurred_at,
  (c.id is not null) as is_corrected
from public.hr_attendance_events e
left join lateral (
  select c1.id, c1.applied_event_type, c1.applied_occurred_at
  from public.hr_attendance_event_corrections c1
  where c1.attendance_event_id = e.id
  order by c1.applied_at desc
  limit 1
) c on true
where public.hr_can_view_employee(e.employee_uid);


create or replace function public.hr_assert_owner(p_permission text)
returns text
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_actor text := public.current_firebase_uid();
begin
  if v_actor is null or public.current_codex_role_key() <> 'owner'
     or not public.has_codex_permission(p_permission) then
    raise exception 'Owner permission required' using errcode = '42501';
  end if;
  return v_actor;
end
$$;
revoke all on function public.hr_assert_owner(text) from public, anon;
grant execute on function public.hr_assert_owner(text) to authenticated;

create or replace function public.hr_assert_member(p_permission text)
returns text
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_actor text := public.current_firebase_uid();
begin
  if v_actor is null or public.current_codex_role_key() <> 'member'
     or not public.has_codex_permission(p_permission) then
    raise exception 'Member self-service permission required' using errcode = '42501';
  end if;
  return v_actor;
end
$$;
revoke all on function public.hr_assert_member(text) from public, anon;
grant execute on function public.hr_assert_member(text) to authenticated;

create or replace function public.hr_assert_employee_scope(
  p_employee_uid text,
  p_permission text
) returns text
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_actor text := public.current_firebase_uid();
begin
  if v_actor is null
     or public.current_codex_role_key() not in ('owner','admin')
     or not public.has_codex_permission(p_permission)
     or not public.hr_can_view_employee(p_employee_uid) then
    raise exception 'HR employee scope or permission denied' using errcode = '42501';
  end if;
  return v_actor;
end
$$;
revoke all on function public.hr_assert_employee_scope(text,text) from public, anon;
grant execute on function public.hr_assert_employee_scope(text,text) to authenticated;

-- 8) RLS is mandatory for every HR table and the views are security-invoker.
alter table public.hr_admin_employee_assignments enable row level security;
alter table public.hr_work_schedule_versions enable row level security;
alter table public.hr_attendance_events enable row level security;
alter table public.hr_attendance_correction_requests enable row level security;
alter table public.hr_attendance_event_corrections enable row level security;
alter table public.hr_leave_types enable row level security;
alter table public.hr_leave_requests enable row level security;

create policy hr_assignments_read_owner_or_assigned_admin
on public.hr_admin_employee_assignments for select to authenticated
using (
  public.current_codex_role_key() = 'owner'
  or admin_uid = public.current_firebase_uid()
);
create policy hr_schedules_read_scoped
on public.hr_work_schedule_versions for select to authenticated
using (
  public.has_codex_permission('hr.schedules.view')
  and public.hr_can_view_employee(employee_uid)
);
create policy hr_attendance_read_scoped
on public.hr_attendance_events for select to authenticated
using (
  public.has_codex_permission('hr.attendance.view')
  and public.hr_can_view_employee(employee_uid)
);
create policy hr_correction_requests_read_management
on public.hr_attendance_correction_requests for select to authenticated
using (
  public.current_codex_role_key() in ('owner','admin')
  and public.has_codex_permission('hr.attendance.correction_review')
  and public.hr_can_view_employee(employee_uid)
);
create policy hr_applied_corrections_read_management
on public.hr_attendance_event_corrections for select to authenticated
using (
  exists (
    select 1 from public.hr_attendance_events e
    where e.id = attendance_event_id
      and public.current_codex_role_key() in ('owner','admin')
      and public.has_codex_permission('hr.attendance.correction_review')
      and public.hr_can_view_employee(e.employee_uid)
  )
);
create policy hr_leave_types_read_active
on public.hr_leave_types for select to authenticated
using (
  public.current_firebase_uid() is not null
  and (
    (public.current_codex_role_key() = 'owner')
    or (is_active and public.current_codex_role_key() in ('admin','member'))
  )
);
create policy hr_leave_requests_read_scoped
on public.hr_leave_requests for select to authenticated
using (
  public.has_codex_permission('hr.leave.view')
  and public.hr_can_view_employee(employee_uid)
);

grant select on public.hr_admin_employee_assignments to authenticated;
grant select on public.hr_work_schedule_versions to authenticated;
grant select on public.hr_attendance_events to authenticated;
grant select on public.hr_attendance_correction_requests to authenticated;
grant select on public.hr_attendance_event_corrections to authenticated;
grant select on public.hr_leave_types to authenticated;
grant select on public.hr_leave_requests to authenticated;
grant select on public.hr_attendance_effective_events to authenticated;
grant select on public.hr_attendance_periods to authenticated;

-- No direct client mutation of immutable/audited HR records.
revoke insert, update, delete, truncate, references, trigger
on public.hr_admin_employee_assignments,
   public.hr_work_schedule_versions,
   public.hr_attendance_events,
   public.hr_attendance_correction_requests,
   public.hr_attendance_event_corrections,
   public.hr_leave_types,
   public.hr_leave_requests
from anon, authenticated;

-- 9) Employee directory is a scoped read-only projection of app_users.
create or replace function public.hr_get_employees()
returns table (
  firebase_uid text,
  full_name text,
  email text,
  job_title text,
  department text,
  is_active boolean
)
language sql stable security definer
set search_path = pg_catalog, public
as $$
  select u.firebase_uid, u.full_name, u.email, u.job_title, u.department, u.is_active
  from public.app_users u
  where u.role = 'member'
    and public.hr_can_view_employee(u.firebase_uid)
  order by u.full_name
$$;
revoke all on function public.hr_get_employees() from public, anon;
grant execute on function public.hr_get_employees() to authenticated;

-- 10) Owner-only explicit Admin assignment management.
create or replace function public.hr_assign_employee_to_admin(
  p_admin_uid text,
  p_employee_uid text
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.assignments.manage');
  v_row public.hr_admin_employee_assignments%rowtype;
begin
  if not exists (
    select 1 from public.app_users
    where firebase_uid = p_admin_uid and role = 'admin' and is_active
  ) then
    raise exception 'Target Admin must be an active Admin account' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.app_users
    where firebase_uid = p_employee_uid and role = 'member' and is_active
  ) then
    raise exception 'Target employee must be an active Member account' using errcode = '22023';
  end if;

  select * into v_row from public.hr_admin_employee_assignments
  where admin_uid = p_admin_uid and employee_uid = p_employee_uid
    and revoked_at is null
  for update;
  if found then return to_jsonb(v_row); end if;

  insert into public.hr_admin_employee_assignments(
    admin_uid, employee_uid, assigned_by_uid
  ) values (p_admin_uid, p_employee_uid, v_actor)
  returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.assignment.created', 'hr_admin_employee_assignment',
    v_row.id::text, to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_assign_employee_to_admin(text,text) from public, anon;
grant execute on function public.hr_assign_employee_to_admin(text,text) to authenticated;

create or replace function public.hr_revoke_admin_employee_assignment(
  p_assignment_id uuid
) returns void
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.assignments.manage');
  v_before public.hr_admin_employee_assignments%rowtype;
begin
  select * into v_before from public.hr_admin_employee_assignments
  where id = p_assignment_id and revoked_at is null
  for update;
  if not found then raise exception 'Active HR assignment not found' using errcode = 'P0002'; end if;

  update public.hr_admin_employee_assignments
  set revoked_at = clock_timestamp()
  where id = p_assignment_id;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.assignment.revoked', 'hr_admin_employee_assignment',
    p_assignment_id::text, to_jsonb(v_before),
    jsonb_build_object('revoked_at', clock_timestamp()));
end
$$;
revoke all on function public.hr_revoke_admin_employee_assignment(uuid) from public, anon;
grant execute on function public.hr_revoke_admin_employee_assignment(uuid) to authenticated;

-- 11) Schedule read/save. The current Cairo date is eligible for same-day updates.
create or replace function public.hr_get_work_schedule(p_employee_uid text default null)
returns table (
  employee_uid text,
  effective_from date,
  required_minutes_by_weekday jsonb
)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_target text := coalesce(p_employee_uid, public.current_firebase_uid());
begin
  if not public.hr_can_view_employee(v_target)
     or not public.has_codex_permission('hr.schedules.view') then
    raise exception 'HR schedule visibility denied' using errcode = '42501';
  end if;
  return query
  select s.employee_uid, s.effective_from, s.required_minutes_by_weekday
  from public.hr_work_schedule_versions s
  where s.employee_uid = v_target
    and s.effective_from <= (now() at time zone 'Africa/Cairo')::date
  order by s.effective_from desc, s.created_at desc
  limit 1;
end
$$;
revoke all on function public.hr_get_work_schedule(text) from public, anon;
grant execute on function public.hr_get_work_schedule(text) to authenticated;

create or replace function public.hr_save_work_schedule(
  p_employee_uid text,
  p_effective_from date,
  p_required_minutes_by_weekday jsonb
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.schedules.manage');
  v_row public.hr_work_schedule_versions%rowtype;
begin
  if not exists (
    select 1 from public.app_users
    where firebase_uid = p_employee_uid and role = 'member' and is_active
  ) then
    raise exception 'Schedule target must be an active Member employee' using errcode = '22023';
  end if;
  if p_effective_from < (clock_timestamp() at time zone 'Africa/Cairo')::date then
    raise exception 'A new schedule cannot be backdated' using errcode = '22023';
  end if;
  insert into public.hr_work_schedule_versions(
    employee_uid, effective_from, required_minutes_by_weekday, created_by_uid
  ) values (
    p_employee_uid, p_effective_from, p_required_minutes_by_weekday, v_actor
  ) returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.schedule.version.created', 'hr_work_schedule_version',
    v_row.id::text, to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_save_work_schedule(text,date,jsonb) from public, anon;
grant execute on function public.hr_save_work_schedule(text,date,jsonb) to authenticated;

-- 12) Trusted online attendance capture. Locking app_users serializes each employee's
-- event stream and prevents concurrent duplicate check-ins/check-outs.
create or replace function public.hr_record_attendance_event(p_event_type text)
returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.attendance.self_record');
  v_last_type text;
  v_row public.hr_attendance_events%rowtype;
begin
  if p_event_type not in ('check_in','check_out') then
    raise exception 'Invalid attendance event type' using errcode = '22023';
  end if;
  perform 1 from public.app_users
  where firebase_uid = v_actor and is_active and role = 'member'
  for update;
  if not found then raise exception 'Active employee account required' using errcode = '42501'; end if;
  if not exists (
    select 1 from public.hr_work_schedule_versions s
    where s.employee_uid = v_actor
      and s.effective_from <= (now() at time zone 'Africa/Cairo')::date
  ) then
    raise exception 'Owner must configure the employee work schedule before attendance can be recorded.'
      using errcode = '23514';
  end if;

  select e.event_type into v_last_type
  from public.hr_attendance_effective_events e
  where e.employee_uid = v_actor
  order by e.occurred_at desc, e.event_order desc
  limit 1;

  if v_last_type = p_event_type then
    raise exception 'Attendance events must alternate. Record the opposite event first.'
      using errcode = '23514';
  end if;

  insert into public.hr_attendance_events(employee_uid, event_type, created_by_uid)
  values (v_actor, p_event_type, v_actor)
  returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.attendance.event.recorded', 'hr_attendance_event',
    v_row.id::text, to_jsonb(v_row));
  return jsonb_build_object(
    'id', v_row.id,
    'employee_uid', v_row.employee_uid,
    'event_type', v_row.event_type,
    'occurred_at', v_row.occurred_at
  );
end
$$;
revoke all on function public.hr_record_attendance_event(text) from public, anon;
grant execute on function public.hr_record_attendance_event(text) to authenticated;

-- 13) Member correction request. The client-provided requested time is never trusted
-- as an actual event timestamp; it is only a proposed value for Owner/Admin review.
create or replace function public.hr_submit_attendance_correction(
  p_attendance_event_id uuid,
  p_requested_event_type text,
  p_requested_occurred_at timestamptz,
  p_reason text
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.attendance.correction_request');
  v_event public.hr_attendance_events%rowtype;
  v_request public.hr_attendance_correction_requests%rowtype;
begin
  if p_requested_event_type not in ('check_in','check_out')
     or p_requested_occurred_at is null
     or length(trim(coalesce(p_reason,''))) = 0 then
    raise exception 'Correction event, requested time, and reason are required'
      using errcode = '22023';
  end if;
  select * into v_event from public.hr_attendance_events
  where id = p_attendance_event_id and employee_uid = v_actor;
  if not found then raise exception 'Attendance event not found' using errcode = 'P0002'; end if;

  insert into public.hr_attendance_correction_requests(
    employee_uid, attendance_event_id, requested_event_type,
    requested_occurred_at, reason
  ) values (
    v_actor, p_attendance_event_id, p_requested_event_type,
    p_requested_occurred_at, trim(p_reason)
  ) returning * into v_request;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.attendance.correction.requested',
    'hr_attendance_correction_request', v_request.id::text, to_jsonb(v_request));
  return v_request.id;
end
$$;
revoke all on function public.hr_submit_attendance_correction(uuid,text,timestamptz,text) from public, anon;
grant execute on function public.hr_submit_attendance_correction(uuid,text,timestamptz,text) to authenticated;

-- 14) Owner/Admin review. An invalid approved timeline is never applied; reviewer must
-- reject with an explanation so the employee can submit a corrected new request.
create or replace function public.hr_review_attendance_correction(
  p_request_id uuid,
  p_decision text,
  p_reason text
) returns void
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.current_firebase_uid();
  v_request public.hr_attendance_correction_requests%rowtype;
  v_event public.hr_attendance_events%rowtype;
  v_previous_type text;
  v_previous_at timestamptz;
  v_invalid boolean;
begin
  if public.current_codex_role_key() not in ('owner','admin')
     or not public.has_codex_permission('hr.attendance.correction_review')
     or length(trim(coalesce(p_reason,''))) = 0
     or p_decision not in ('approved','rejected') then
    raise exception 'Authorized correction review and mandatory reason required'
      using errcode = '42501';
  end if;

  select * into v_request
  from public.hr_attendance_correction_requests
  where id = p_request_id
  for update;
  if not found or v_request.decision <> 'pending' then
    raise exception 'Pending attendance correction request not found' using errcode = 'P0002';
  end if;
  if not public.hr_can_view_employee(v_request.employee_uid) then
    raise exception 'Employee is outside the reviewer assignment scope' using errcode = '42501';
  end if;

  perform 1 from public.app_users
  where firebase_uid = v_request.employee_uid
  for update;

  select * into v_event from public.hr_attendance_events
  where id = v_request.attendance_event_id;
  select event_type, occurred_at into v_previous_type, v_previous_at
  from public.hr_attendance_effective_events
  where id = v_request.attendance_event_id;

  if p_decision = 'approved' then
    with proposed as (
      select
        e.event_order,
        e.id,
        case when e.id = v_request.attendance_event_id
          then v_request.requested_event_type else e.event_type end as event_type,
        case when e.id = v_request.attendance_event_id
          then v_request.requested_occurred_at else e.occurred_at end as occurred_at
      from public.hr_attendance_effective_events e
      where e.employee_uid = v_request.employee_uid
    ), sequenced as (
      select event_type,
        lag(event_type) over (order by occurred_at, event_order) as previous_type
      from proposed
    )
    select exists(
      select 1 from sequenced where event_type = previous_type
    ) into v_invalid;

    if v_invalid then
      raise exception 'This correction would break check-in/check-out order. Reject it with an explanation and ask the employee to submit a corrected request.'
        using errcode = '23514';
    end if;

    insert into public.hr_attendance_event_corrections(
      request_id, attendance_event_id, previous_event_type, previous_occurred_at,
      applied_event_type, applied_occurred_at, applied_by_uid
    ) values (
      v_request.id, v_request.attendance_event_id, v_previous_type, v_previous_at,
      v_request.requested_event_type, v_request.requested_occurred_at, v_actor
    );
  end if;

  update public.hr_attendance_correction_requests
  set decision = p_decision,
      reviewed_at = clock_timestamp(),
      reviewed_by_uid = v_actor,
      review_reason = trim(p_reason)
  where id = v_request.id;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.attendance.correction.' || p_decision,
    'hr_attendance_correction_request', v_request.id::text,
    to_jsonb(v_request),
    jsonb_build_object('decision',p_decision,'review_reason',trim(p_reason),
      'attendance_event_id',v_request.attendance_event_id));

  insert into public.notifications(recipient_uid, title, body, category)
  values (
    v_request.employee_uid,
    case when p_decision = 'approved' then 'Attendance correction approved' else 'Attendance correction rejected' end,
    case when p_decision = 'approved' then 'Your attendance correction request was approved.' else 'Your attendance correction request was rejected.' end,
    'hr'
  );
end
$$;
revoke all on function public.hr_review_attendance_correction(uuid,text,text) from public, anon;
grant execute on function public.hr_review_attendance_correction(uuid,text,text) to authenticated;

-- 15) Server-computed summaries. Complete pairs are grouped by the Cairo date of
-- check-in; cross-midnight duration remains whole and open periods are not counted.
create or replace function public.hr_get_attendance_workday_summaries(
  p_employee_uid text default null,
  p_from date default null,
  p_through date default null
) returns table (
  employee_uid text,
  work_date date,
  required_minutes integer,
  worked_seconds bigint
)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_target text := coalesce(p_employee_uid, public.current_firebase_uid());
begin
  if not public.hr_can_view_employee(v_target)
     or not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Attendance summary visibility denied' using errcode = '42501';
  end if;
  return query
  with ordered as (
    select e.*,
      lead(e.event_type) over (
        partition by e.employee_uid order by e.occurred_at, e.event_order
      ) as next_type,
      lead(e.occurred_at) over (
        partition by e.employee_uid order by e.occurred_at, e.event_order
      ) as next_at
    from public.hr_attendance_effective_events e
    where e.employee_uid = v_target
  ), daily as (
    select
      v_target as employee_uid,
      (occurred_at at time zone 'Africa/Cairo')::date as work_date,
      floor(sum(extract(epoch from (next_at - occurred_at))))::bigint as worked_seconds
    from ordered
    where event_type = 'check_in' and next_type = 'check_out'
    group by (occurred_at at time zone 'Africa/Cairo')::date
  )
  select d.employee_uid, d.work_date,
    case extract(isodow from d.work_date)::integer
      when 1 then nullif(s.required_minutes_by_weekday->>'monday','null')::integer
      when 2 then nullif(s.required_minutes_by_weekday->>'tuesday','null')::integer
      when 3 then nullif(s.required_minutes_by_weekday->>'wednesday','null')::integer
      when 4 then nullif(s.required_minutes_by_weekday->>'thursday','null')::integer
      when 5 then nullif(s.required_minutes_by_weekday->>'friday','null')::integer
      when 6 then nullif(s.required_minutes_by_weekday->>'saturday','null')::integer
      when 7 then nullif(s.required_minutes_by_weekday->>'sunday','null')::integer
    end,
    d.worked_seconds
  from daily d
  left join lateral (
    select sv.required_minutes_by_weekday
    from public.hr_work_schedule_versions sv
    where sv.employee_uid = d.employee_uid
      and sv.effective_from <= d.work_date
    order by sv.effective_from desc, sv.created_at desc
    limit 1
  ) s on true
  where (p_from is null or d.work_date >= p_from)
    and (p_through is null or d.work_date <= p_through)
  order by d.work_date desc;
end
$$;
revoke all on function public.hr_get_attendance_workday_summaries(text,date,date) from public, anon;
grant execute on function public.hr_get_attendance_workday_summaries(text,date,date) to authenticated;

-- 16) Owner-managed leave types. There is deliberately no paid flag or balance.
create or replace function public.hr_save_leave_type(
  p_leave_type_id uuid,
  p_name text,
  p_description text,
  p_is_active boolean
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.leave.types.manage');
  v_before public.hr_leave_types%rowtype;
  v_row public.hr_leave_types%rowtype;
begin
  if length(trim(coalesce(p_name,''))) = 0 then
    raise exception 'Leave type name is required' using errcode = '22023';
  end if;
  if p_leave_type_id is null then
    insert into public.hr_leave_types(name, description, is_active, created_by_uid)
    values (trim(p_name), nullif(trim(coalesce(p_description,'')),''), p_is_active, v_actor)
    returning * into v_row;
  else
    select * into v_before from public.hr_leave_types where id = p_leave_type_id for update;
    if not found then raise exception 'Leave type not found' using errcode = 'P0002'; end if;
    update public.hr_leave_types
    set name = trim(p_name),
        description = nullif(trim(coalesce(p_description,'')),''),
        is_active = p_is_active,
        updated_at = clock_timestamp()
    where id = p_leave_type_id
    returning * into v_row;
  end if;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.leave_type.saved', 'hr_leave_type', v_row.id::text,
    case when p_leave_type_id is null then null else to_jsonb(v_before) end,
    to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_save_leave_type(uuid,text,text,boolean) from public, anon;
grant execute on function public.hr_save_leave_type(uuid,text,text,boolean) to authenticated;

-- 17) Leave overlap validation uses one local Cairo calendar-minute axis and locks the
-- employee identity row so concurrent requests cannot both pass the overlap check.
create or replace function public.hr_submit_leave_request(
  p_leave_type_id uuid,
  p_period_kind text,
  p_start_date date,
  p_end_date date,
  p_start_minute_of_day integer,
  p_end_minute_of_day integer,
  p_reason text
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.leave.request');
  v_type public.hr_leave_types%rowtype;
  v_start bigint;
  v_end bigint;
  v_existing_start bigint;
  v_existing_end bigint;
  v_overlap boolean;
  v_row public.hr_leave_requests%rowtype;
begin
  if length(trim(coalesce(p_reason,''))) = 0 or p_start_date is null
     or p_end_date is null or p_end_date < p_start_date then
    raise exception 'Valid leave dates and a mandatory reason are required' using errcode = '22023';
  end if;
  if p_period_kind = 'full_days' then
    if p_start_minute_of_day is not null or p_end_minute_of_day is not null then
      raise exception 'Full-day leave must not include time boundaries' using errcode = '22023';
    end if;
    v_start := (p_start_date - date '1970-01-01')::bigint * 1440;
    v_end := ((p_end_date - date '1970-01-01')::bigint + 1) * 1440;
  elsif p_period_kind = 'hourly' then
    if p_start_date <> p_end_date
       or p_start_minute_of_day not between 0 and 1439
       or p_end_minute_of_day not between 1 and 1440
       or p_start_minute_of_day >= p_end_minute_of_day then
      raise exception 'Hourly leave must be a valid same-day interval' using errcode = '22023';
    end if;
    v_start := (p_start_date - date '1970-01-01')::bigint * 1440 + p_start_minute_of_day;
    v_end := (p_start_date - date '1970-01-01')::bigint * 1440 + p_end_minute_of_day;
  else
    raise exception 'Unknown leave period kind' using errcode = '22023';
  end if;

  perform 1 from public.app_users
  where firebase_uid = v_actor and is_active and role = 'member'
  for update;
  if not found then raise exception 'Active employee account required' using errcode = '42501'; end if;

  select * into v_type from public.hr_leave_types
  where id = p_leave_type_id and is_active;
  if not found then raise exception 'Active leave type not found' using errcode = 'P0002'; end if;

  select exists (
    select 1
    from public.hr_leave_requests r
    where r.employee_uid = v_actor
      and r.decision in ('pending','approved')
      and v_start < case when r.period_kind = 'full_days'
        then ((r.end_date - date '1970-01-01')::bigint + 1) * 1440
        else (r.start_date - date '1970-01-01')::bigint * 1440 + r.end_minute_of_day end
      and case when r.period_kind = 'full_days'
        then (r.start_date - date '1970-01-01')::bigint * 1440
        else (r.start_date - date '1970-01-01')::bigint * 1440 + r.start_minute_of_day end < v_end
  ) into v_overlap;
  if v_overlap then
    raise exception 'This leave period overlaps a pending or approved request'
      using errcode = '23P01';
  end if;

  insert into public.hr_leave_requests(
    employee_uid, leave_type_id, leave_type_name_snapshot, period_kind,
    start_date, end_date, start_minute_of_day, end_minute_of_day, reason
  ) values (
    v_actor, p_leave_type_id, v_type.name, p_period_kind,
    p_start_date, p_end_date, p_start_minute_of_day, p_end_minute_of_day,
    trim(p_reason)
  ) returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.leave.requested', 'hr_leave_request',
    v_row.id::text, to_jsonb(v_row));
  return v_row.id;
end
$$;
revoke all on function public.hr_submit_leave_request(uuid,text,date,date,integer,integer,text) from public, anon;
grant execute on function public.hr_submit_leave_request(uuid,text,date,date,integer,integer,text) to authenticated;

-- 18) Only Owner can approve/reject leave. No employee cancellation endpoint exists.
create or replace function public.hr_review_leave_request(
  p_request_id uuid,
  p_decision text,
  p_reason text
) returns void
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.leave.review');
  v_request public.hr_leave_requests%rowtype;
begin
  if p_decision not in ('approved','rejected')
     or length(trim(coalesce(p_reason,''))) = 0 then
    raise exception 'Owner decision and mandatory reason are required' using errcode = '22023';
  end if;
  select * into v_request from public.hr_leave_requests
  where id = p_request_id
  for update;
  if not found or v_request.decision <> 'pending' then
    raise exception 'Pending leave request not found' using errcode = 'P0002';
  end if;

  update public.hr_leave_requests
  set decision = p_decision,
      reviewed_at = clock_timestamp(),
      reviewed_by_uid = v_actor,
      review_reason = trim(p_reason)
  where id = p_request_id;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.leave.' || p_decision, 'hr_leave_request',
    p_request_id::text, to_jsonb(v_request),
    jsonb_build_object('decision',p_decision,'review_reason',trim(p_reason)));

  insert into public.notifications(recipient_uid, title, body, category)
  values (
    v_request.employee_uid,
    case when p_decision = 'approved' then 'Leave request approved' else 'Leave request rejected' end,
    case when p_decision = 'approved' then 'Your leave request was approved.' else 'Your leave request was rejected.' end,
    'hr'
  );
end
$$;
revoke all on function public.hr_review_leave_request(uuid,text,text) from public, anon;
grant execute on function public.hr_review_leave_request(uuid,text,text) to authenticated;


-- 20) Idempotent workday deficit dispatch. A trusted scheduled Edge Function may call
-- this after a Cairo workday closes; it is not executable by ordinary authenticated users.
create table if not exists public.hr_workday_deficit_notification_log (
  employee_uid text not null references public.app_users(firebase_uid),
  work_date date not null,
  recipient_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  primary key(employee_uid, work_date, recipient_uid)
);
alter table public.hr_workday_deficit_notification_log enable row level security;
revoke all on public.hr_workday_deficit_notification_log from anon, authenticated;

create or replace function public.hr_emit_workday_deficit_notifications(
  p_work_date date
) returns integer
language plpgsql security definer
set search_path = pg_catalog, public
as $
declare
  v_summary record;
  v_recipient text;
  v_inserted integer;
  v_total integer := 0;
begin
  if p_work_date is null or p_work_date >= (now() at time zone 'Africa/Cairo')::date then
    raise exception 'Deficit notifications are dispatched only for a completed Cairo date'
      using errcode = '22023';
  end if;

  for v_summary in
    with ordered as (
      select e.*,
        lead(e.event_type) over (
          partition by e.employee_uid order by e.occurred_at, e.event_order
        ) as next_type,
        lead(e.occurred_at) over (
          partition by e.employee_uid order by e.occurred_at, e.event_order
        ) as next_at
      from public.hr_attendance_effective_events e
    ), daily as (
      select employee_uid,
        (occurred_at at time zone 'Africa/Cairo')::date as work_date,
        floor(sum(extract(epoch from (next_at - occurred_at))))::bigint as worked_seconds
      from ordered
      where event_type = 'check_in' and next_type = 'check_out'
      group by employee_uid, (occurred_at at time zone 'Africa/Cairo')::date
    )
    select d.employee_uid, d.work_date,
      case extract(isodow from d.work_date)::integer
        when 1 then nullif(s.required_minutes_by_weekday->>'monday','null')::integer
        when 2 then nullif(s.required_minutes_by_weekday->>'tuesday','null')::integer
        when 3 then nullif(s.required_minutes_by_weekday->>'wednesday','null')::integer
        when 4 then nullif(s.required_minutes_by_weekday->>'thursday','null')::integer
        when 5 then nullif(s.required_minutes_by_weekday->>'friday','null')::integer
        when 6 then nullif(s.required_minutes_by_weekday->>'saturday','null')::integer
        when 7 then nullif(s.required_minutes_by_weekday->>'sunday','null')::integer
      end as required_minutes,
      d.worked_seconds
    from daily d
    join lateral (
      select sv.required_minutes_by_weekday
      from public.hr_work_schedule_versions sv
      where sv.employee_uid = d.employee_uid
        and sv.effective_from <= d.work_date
      order by sv.effective_from desc, sv.created_at desc
      limit 1
    ) s on true
    where d.work_date = p_work_date
  loop
    if v_summary.required_minutes is not null
       and v_summary.worked_seconds < v_summary.required_minutes * 60 then
      for v_recipient in
        select v_summary.employee_uid
        union
        select u.firebase_uid from public.app_users u
        where u.role = 'owner' and u.is_active
      loop
        insert into public.hr_workday_deficit_notification_log(
          employee_uid, work_date, recipient_uid
        ) values (v_summary.employee_uid, p_work_date, v_recipient)
        on conflict do nothing;
        get diagnostics v_inserted = row_count;
        if v_inserted = 1 then
          insert into public.notifications(recipient_uid, title, body, category)
          values (
            v_recipient,
            'Workday target not reached',
            case when v_recipient = v_summary.employee_uid
              then 'Your recorded work time was below the required target for this workday.'
              else 'An assigned employee recorded less time than the required workday target.'
            end,
            'hr'
          );
          v_total := v_total + 1;
        end if;
      end loop;
    end if;
  end loop;
  return v_total;
end
$;
revoke all on function public.hr_emit_workday_deficit_notifications(date)
  from public, anon, authenticated;
grant execute on function public.hr_emit_workday_deficit_notifications(date)
  to service_role;

-- 21) Document immutable / retention semantics directly on schema objects.
comment on table public.hr_attendance_events is
  'Immutable trusted UTC event stream. Never delete or rewrite original attendance events.';
comment on table public.hr_attendance_event_corrections is
  'Append-only approved corrections. Original attendance events remain preserved.';
comment on table public.hr_attendance_correction_requests is
  'Employee correction submissions and management decisions. Members have no SELECT access.';
comment on table public.hr_admin_employee_assignments is
  'Auditable many-to-many Admin-to-Member assignment history. Owner-only mutation.';
comment on table public.hr_work_schedule_versions is
  'Append-only effective-dated weekly required-minute targets. Same-day Cairo updates are allowed.';
comment on table public.hr_leave_requests is
  'Unpaid leave requests with no annual balance, no employee cancellation, and serialized overlap validation.';
comment on table public.hr_leave_types is
  'Owner-managed leave catalogue. No paid flag or employee balance is modeled.';
comment on table public.hr_workday_deficit_notification_log is
  'Idempotency log for trusted post-workday deficit notifications to employee and active Owners.';

commit;

          and (value #>> '{}')::integer between 1 and 1440
        )
      )
      from jsonb_each(p_minutes)
    ),
    false
  )
$;
revoke all on function public.hr_is_valid_weekly_minutes(jsonb) from public, anon;
grant execute on function public.hr_is_valid_weekly_minutes(jsonb) to authenticated;

insert into public.permissions(permission_key, description) values
  ('hr.employees.view', 'عرض الموظفين ضمن نطاق HR المسموح'),
  ('hr.employees.manage', 'إدارة بيانات الموظفين'),
  ('hr.assignments.manage', 'إدارة تعيين الموظفين للمسؤولين'),
  ('hr.schedules.view', 'عرض جداول ساعات العمل'),
  ('hr.schedules.manage', 'إدارة أهداف ساعات العمل الأسبوعية'),
  ('hr.attendance.view', 'عرض سجلات الحضور ضمن النطاق'),
  ('hr.attendance.self_record', 'تسجيل الموظف حضوره وانصرافه'),
  ('hr.attendance.correction_request', 'طلب تصحيح حدث حضور'),
  ('hr.attendance.correction_review', 'مراجعة طلبات تصحيح الحضور'),
  ('hr.leave.view', 'عرض سجلات الإجازات ضمن النطاق'),
  ('hr.leave.request', 'تقديم طلب إجازة'),
  ('hr.leave.types.manage', 'إدارة أنواع الإجازات'),
  ('hr.leave.review', 'اعتماد أو رفض طلبات الإجازات')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
select r.role_key, p.permission_key,
  case
    when r.role_key = 'owner' then true
    when r.role_key = 'admin' then p.permission_key in (
      'hr.employees.view',
      'hr.schedules.view',
      'hr.attendance.view',
      'hr.attendance.correction_review',
      'hr.leave.view'
    )
    when r.role_key = 'member' then p.permission_key in (
      'hr.schedules.view',
      'hr.attendance.view',
      'hr.attendance.self_record',
      'hr.attendance.correction_request',
      'hr.leave.view',
      'hr.leave.request'
    )
    else false
  end
from public.roles r
cross join public.permissions p
where p.permission_key like 'hr.%'
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;

-- 2) Explicit, many-to-many Admin/employee assignment history.
create table if not exists public.hr_admin_employee_assignments (
  id uuid primary key default gen_random_uuid(),
  admin_uid text not null references public.app_users(firebase_uid),
  employee_uid text not null references public.app_users(firebase_uid),
  assigned_by_uid text not null references public.app_users(firebase_uid),
  assigned_at timestamptz not null default clock_timestamp(),
  revoked_at timestamptz,
  check (admin_uid <> employee_uid),
  check (revoked_at is null or revoked_at >= assigned_at)
);
create unique index if not exists uq_hr_active_admin_employee
  on public.hr_admin_employee_assignments(admin_uid, employee_uid)
  where revoked_at is null;
create index if not exists idx_hr_assignment_employee
  on public.hr_admin_employee_assignments(employee_uid, admin_uid)
  where revoked_at is null;
create index if not exists idx_hr_assignment_admin
  on public.hr_admin_employee_assignments(admin_uid, assigned_at desc);

-- 3) Effective-dated weekly required work duration. Null weekday means rest day.
-- Multiple versions on the same Cairo date are retained; latest created version wins.
create table if not exists public.hr_work_schedule_versions (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  effective_from date not null,
  required_minutes_by_weekday jsonb not null,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  check (
    jsonb_typeof(required_minutes_by_weekday) = 'object'
    and jsonb_object_length(required_minutes_by_weekday) = 7
    and required_minutes_by_weekday ?& array[
      'monday','tuesday','wednesday','thursday','friday','saturday','sunday'
    ]
    and (
      select bool_and(
        value = 'null'::jsonb
        or (
          jsonb_typeof(value) = 'number'
          and (value #>> '{}') ~ '^[0-9]+$'
          and (value #>> '{}')::integer between 1 and 1440
        )
      )
      from jsonb_each(required_minutes_by_weekday)
    )
  )
);
create index if not exists idx_hr_schedule_effective
  on public.hr_work_schedule_versions(employee_uid, effective_from desc, created_at desc);

-- 4) Immutable trusted attendance event stream.
create table if not exists public.hr_attendance_events (
  id uuid primary key default gen_random_uuid(),
  event_order bigint generated always as identity unique,
  employee_uid text not null references public.app_users(firebase_uid),
  event_type text not null check (event_type in ('check_in','check_out')),
  occurred_at timestamptz not null default clock_timestamp(),
  created_by_uid text not null references public.app_users(firebase_uid),
  check (created_by_uid = employee_uid)
);
create index if not exists idx_hr_attendance_employee_order
  on public.hr_attendance_events(employee_uid, event_order desc);
create index if not exists idx_hr_attendance_employee_time
  on public.hr_attendance_events(employee_uid, occurred_at desc);

-- 5) Correction requests are separate from original immutable attendance events.
create table if not exists public.hr_attendance_correction_requests (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  attendance_event_id uuid not null references public.hr_attendance_events(id),
  requested_event_type text not null check (requested_event_type in ('check_in','check_out')),
  requested_occurred_at timestamptz not null,
  reason text not null check (length(trim(reason)) > 0),
  decision text not null default 'pending'
    check (decision in ('pending','approved','rejected')),
  submitted_at timestamptz not null default clock_timestamp(),
  reviewed_at timestamptz,
  reviewed_by_uid text references public.app_users(firebase_uid),
  review_reason text,
  check (
    (decision = 'pending' and reviewed_at is null and reviewed_by_uid is null)
    or
    (decision <> 'pending' and reviewed_at is not null
      and reviewed_by_uid is not null and length(trim(coalesce(review_reason,''))) > 0)
  )
);
create unique index if not exists uq_hr_pending_correction_per_event
  on public.hr_attendance_correction_requests(attendance_event_id)
  where decision = 'pending';
create index if not exists idx_hr_correction_employee
  on public.hr_attendance_correction_requests(employee_uid, submitted_at desc);
create index if not exists idx_hr_correction_review_queue
  on public.hr_attendance_correction_requests(decision, submitted_at)
  where decision = 'pending';

create table if not exists public.hr_attendance_event_corrections (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique
    references public.hr_attendance_correction_requests(id),
  attendance_event_id uuid not null
    references public.hr_attendance_events(id),
  previous_event_type text not null check (previous_event_type in ('check_in','check_out')),
  previous_occurred_at timestamptz not null,
  applied_event_type text not null check (applied_event_type in ('check_in','check_out')),
  applied_occurred_at timestamptz not null,
  applied_by_uid text not null references public.app_users(firebase_uid),
  applied_at timestamptz not null default clock_timestamp()
);
create index if not exists idx_hr_applied_corrections_event
  on public.hr_attendance_event_corrections(attendance_event_id, applied_at desc);

-- Effective timeline preserves originals and overlays the latest approved correction.
create or replace view public.hr_attendance_effective_events
with (security_invoker = true)
as
select
  e.id,
  e.event_order,
  e.employee_uid,
  coalesce(c.applied_event_type, e.event_type) as event_type,
  coalesce(c.applied_occurred_at, e.occurred_at) as occurred_at,
  e.occurred_at as original_occurred_at,
  (c.id is not null) as is_corrected
from public.hr_attendance_events e
left join lateral (
  select c1.id, c1.applied_event_type, c1.applied_occurred_at
  from public.hr_attendance_event_corrections c1
  where c1.attendance_event_id = e.id
  order by c1.applied_at desc
  limit 1
) c on true;

-- Open periods stay open; 12 elapsed hours only sets a review flag.
create or replace view public.hr_attendance_periods
with (security_invoker = true)
as
with ordered as (
  select
    e.*,
    lead(e.event_type) over (
      partition by e.employee_uid order by e.occurred_at, e.event_order
    ) as next_event_type,
    lead(e.occurred_at) over (
      partition by e.employee_uid order by e.occurred_at, e.event_order
    ) as next_occurred_at,
    lead(e.id) over (
      partition by e.employee_uid order by e.occurred_at, e.event_order
    ) as next_event_id
  from public.hr_attendance_effective_events e
)
select
  id as check_in_event_id,
  employee_uid,
  occurred_at as check_in_at,
  next_event_id as check_out_event_id,
  next_occurred_at as check_out_at,
  case when next_event_type = 'check_out'
    then extract(epoch from (next_occurred_at - occurred_at))::bigint
    else null end as worked_seconds,
  (next_event_type is distinct from 'check_out') as is_open,
  (next_event_type is distinct from 'check_out'
    and clock_timestamp() - occurred_at >= interval '12 hours') as needs_management_review
from ordered
where event_type = 'check_in';

-- 6) Owner-configured leave catalogue. All leave is unpaid; no balance exists.
create table if not exists public.hr_leave_types (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  description text,
  is_active boolean not null default true,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);
create unique index if not exists uq_hr_leave_type_name
  on public.hr_leave_types(lower(name));
create index if not exists idx_hr_leave_types_active
  on public.hr_leave_types(is_active, name);

create table if not exists public.hr_leave_requests (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  leave_type_id uuid not null references public.hr_leave_types(id),
  leave_type_name_snapshot text not null,
  period_kind text not null check (period_kind in ('full_days','hourly')),
  start_date date not null,
  end_date date not null,
  start_minute_of_day integer,
  end_minute_of_day integer,
  reason text not null check (length(trim(reason)) > 0),
  decision text not null default 'pending'
    check (decision in ('pending','approved','rejected')),
  submitted_at timestamptz not null default clock_timestamp(),
  reviewed_at timestamptz,
  reviewed_by_uid text references public.app_users(firebase_uid),
  review_reason text,
  check (end_date >= start_date),
  check (
    (period_kind = 'full_days'
      and start_minute_of_day is null and end_minute_of_day is null)
    or
    (period_kind = 'hourly'
      and start_date = end_date
      and start_minute_of_day between 0 and 1439
      and end_minute_of_day between 1 and 1440
      and start_minute_of_day < end_minute_of_day)
  ),
  check (
    (decision = 'pending' and reviewed_at is null and reviewed_by_uid is null)
    or
    (decision <> 'pending' and reviewed_at is not null
      and reviewed_by_uid is not null and length(trim(coalesce(review_reason,''))) > 0)
  )
);
create index if not exists idx_hr_leave_employee_history
  on public.hr_leave_requests(employee_uid, submitted_at desc);
create index if not exists idx_hr_leave_review_queue
  on public.hr_leave_requests(decision, submitted_at)
  where decision = 'pending';

-- 7) Narrow helper functions. SECURITY DEFINER is used only to evaluate assignment
-- scope without recursive RLS; callers cannot supply an actor UID.
create or replace function public.hr_can_view_employee(p_employee_uid text)
returns boolean
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.current_firebase_uid();
  v_role text := public.current_codex_role_key();
begin
  if v_actor is null or p_employee_uid is null then return false; end if;
  if v_role = 'owner' then return true; end if;
  if v_role = 'member' then return v_actor = p_employee_uid; end if;
  if v_role = 'admin' then
    return exists (
      select 1 from public.hr_admin_employee_assignments a
      where a.admin_uid = v_actor
        and a.employee_uid = p_employee_uid
        and a.revoked_at is null
    );
  end if;
  return false;
end
$$;
revoke all on function public.hr_can_view_employee(text) from public, anon;
grant execute on function public.hr_can_view_employee(text) to authenticated;

create or replace function public.hr_assert_owner(p_permission text)
returns text
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_actor text := public.current_firebase_uid();
begin
  if v_actor is null or public.current_codex_role_key() <> 'owner'
     or not public.has_codex_permission(p_permission) then
    raise exception 'Owner permission required' using errcode = '42501';
  end if;
  return v_actor;
end
$$;
revoke all on function public.hr_assert_owner(text) from public, anon;
grant execute on function public.hr_assert_owner(text) to authenticated;

create or replace function public.hr_assert_member(p_permission text)
returns text
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_actor text := public.current_firebase_uid();
begin
  if v_actor is null or public.current_codex_role_key() <> 'member'
     or not public.has_codex_permission(p_permission) then
    raise exception 'Member self-service permission required' using errcode = '42501';
  end if;
  return v_actor;
end
$$;
revoke all on function public.hr_assert_member(text) from public, anon;
grant execute on function public.hr_assert_member(text) to authenticated;

create or replace function public.hr_assert_employee_scope(
  p_employee_uid text,
  p_permission text
) returns text
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_actor text := public.current_firebase_uid();
begin
  if v_actor is null
     or public.current_codex_role_key() not in ('owner','admin')
     or not public.has_codex_permission(p_permission)
     or not public.hr_can_view_employee(p_employee_uid) then
    raise exception 'HR employee scope or permission denied' using errcode = '42501';
  end if;
  return v_actor;
end
$$;
revoke all on function public.hr_assert_employee_scope(text,text) from public, anon;
grant execute on function public.hr_assert_employee_scope(text,text) to authenticated;

-- 8) RLS is mandatory for every HR table and the views are security-invoker.
alter table public.hr_admin_employee_assignments enable row level security;
alter table public.hr_work_schedule_versions enable row level security;
alter table public.hr_attendance_events enable row level security;
alter table public.hr_attendance_correction_requests enable row level security;
alter table public.hr_attendance_event_corrections enable row level security;
alter table public.hr_leave_types enable row level security;
alter table public.hr_leave_requests enable row level security;

create policy hr_assignments_read_owner_or_assigned_admin
on public.hr_admin_employee_assignments for select to authenticated
using (
  public.current_codex_role_key() = 'owner'
  or admin_uid = public.current_firebase_uid()
);
create policy hr_schedules_read_scoped
on public.hr_work_schedule_versions for select to authenticated
using (
  public.has_codex_permission('hr.schedules.view')
  and public.hr_can_view_employee(employee_uid)
);
create policy hr_attendance_read_scoped
on public.hr_attendance_events for select to authenticated
using (
  public.has_codex_permission('hr.attendance.view')
  and public.hr_can_view_employee(employee_uid)
);
create policy hr_correction_requests_read_management
on public.hr_attendance_correction_requests for select to authenticated
using (
  public.current_codex_role_key() in ('owner','admin')
  and public.has_codex_permission('hr.attendance.correction_review')
  and public.hr_can_view_employee(employee_uid)
);
create policy hr_applied_corrections_read_management
on public.hr_attendance_event_corrections for select to authenticated
using (
  exists (
    select 1 from public.hr_attendance_events e
    where e.id = attendance_event_id
      and public.current_codex_role_key() in ('owner','admin')
      and public.has_codex_permission('hr.attendance.correction_review')
      and public.hr_can_view_employee(e.employee_uid)
  )
);
create policy hr_leave_types_read_active
on public.hr_leave_types for select to authenticated
using (
  public.current_firebase_uid() is not null
  and (
    (public.current_codex_role_key() = 'owner')
    or (is_active and public.current_codex_role_key() in ('admin','member'))
  )
);
create policy hr_leave_requests_read_scoped
on public.hr_leave_requests for select to authenticated
using (
  public.has_codex_permission('hr.leave.view')
  and public.hr_can_view_employee(employee_uid)
);

grant select on public.hr_admin_employee_assignments to authenticated;
grant select on public.hr_work_schedule_versions to authenticated;
grant select on public.hr_attendance_events to authenticated;
grant select on public.hr_attendance_correction_requests to authenticated;
grant select on public.hr_attendance_event_corrections to authenticated;
grant select on public.hr_leave_types to authenticated;
grant select on public.hr_leave_requests to authenticated;
grant select on public.hr_attendance_effective_events to authenticated;
grant select on public.hr_attendance_periods to authenticated;

-- No direct client mutation of immutable/audited HR records.
revoke insert, update, delete, truncate, references, trigger
on public.hr_admin_employee_assignments,
   public.hr_work_schedule_versions,
   public.hr_attendance_events,
   public.hr_attendance_correction_requests,
   public.hr_attendance_event_corrections,
   public.hr_leave_types,
   public.hr_leave_requests
from anon, authenticated;

-- 9) Employee directory is a scoped read-only projection of app_users.
create or replace function public.hr_get_employees()
returns table (
  firebase_uid text,
  full_name text,
  email text,
  job_title text,
  department text,
  is_active boolean
)
language sql stable security definer
set search_path = pg_catalog, public
as $$
  select u.firebase_uid, u.full_name, u.email, u.job_title, u.department, u.is_active
  from public.app_users u
  where u.role = 'member'
    and public.hr_can_view_employee(u.firebase_uid)
  order by u.full_name
$$;
revoke all on function public.hr_get_employees() from public, anon;
grant execute on function public.hr_get_employees() to authenticated;

-- 10) Owner-only explicit Admin assignment management.
create or replace function public.hr_assign_employee_to_admin(
  p_admin_uid text,
  p_employee_uid text
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.assignments.manage');
  v_row public.hr_admin_employee_assignments%rowtype;
begin
  if not exists (
    select 1 from public.app_users
    where firebase_uid = p_admin_uid and role = 'admin' and is_active
  ) then
    raise exception 'Target Admin must be an active Admin account' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.app_users
    where firebase_uid = p_employee_uid and role = 'member' and is_active
  ) then
    raise exception 'Target employee must be an active Member account' using errcode = '22023';
  end if;

  select * into v_row from public.hr_admin_employee_assignments
  where admin_uid = p_admin_uid and employee_uid = p_employee_uid
    and revoked_at is null
  for update;
  if found then return to_jsonb(v_row); end if;

  insert into public.hr_admin_employee_assignments(
    admin_uid, employee_uid, assigned_by_uid
  ) values (p_admin_uid, p_employee_uid, v_actor)
  returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.assignment.created', 'hr_admin_employee_assignment',
    v_row.id::text, to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_assign_employee_to_admin(text,text) from public, anon;
grant execute on function public.hr_assign_employee_to_admin(text,text) to authenticated;

create or replace function public.hr_revoke_admin_employee_assignment(
  p_assignment_id uuid
) returns void
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.assignments.manage');
  v_before public.hr_admin_employee_assignments%rowtype;
begin
  select * into v_before from public.hr_admin_employee_assignments
  where id = p_assignment_id and revoked_at is null
  for update;
  if not found then raise exception 'Active HR assignment not found' using errcode = 'P0002'; end if;

  update public.hr_admin_employee_assignments
  set revoked_at = clock_timestamp()
  where id = p_assignment_id;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.assignment.revoked', 'hr_admin_employee_assignment',
    p_assignment_id::text, to_jsonb(v_before),
    jsonb_build_object('revoked_at', clock_timestamp()));
end
$$;
revoke all on function public.hr_revoke_admin_employee_assignment(uuid) from public, anon;
grant execute on function public.hr_revoke_admin_employee_assignment(uuid) to authenticated;

-- 11) Schedule read/save. The current Cairo date is eligible for same-day updates.
create or replace function public.hr_get_work_schedule(p_employee_uid text default null)
returns table (
  employee_uid text,
  effective_from date,
  required_minutes_by_weekday jsonb
)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_target text := coalesce(p_employee_uid, public.current_firebase_uid());
begin
  if not public.hr_can_view_employee(v_target)
     or not public.has_codex_permission('hr.schedules.view') then
    raise exception 'HR schedule visibility denied' using errcode = '42501';
  end if;
  return query
  select s.employee_uid, s.effective_from, s.required_minutes_by_weekday
  from public.hr_work_schedule_versions s
  where s.employee_uid = v_target
    and s.effective_from <= (clock_timestamp() at time zone 'Africa/Cairo')::date
  order by s.effective_from desc, s.created_at desc
  limit 1;
end
$$;
revoke all on function public.hr_get_work_schedule(text) from public, anon;
grant execute on function public.hr_get_work_schedule(text) to authenticated;

create or replace function public.hr_save_work_schedule(
  p_employee_uid text,
  p_effective_from date,
  p_required_minutes_by_weekday jsonb
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.schedules.manage');
  v_row public.hr_work_schedule_versions%rowtype;
begin
  if not exists (
    select 1 from public.app_users
    where firebase_uid = p_employee_uid and role = 'member' and is_active
  ) then
    raise exception 'Schedule target must be an active Member employee' using errcode = '22023';
  end if;
  if p_effective_from < (clock_timestamp() at time zone 'Africa/Cairo')::date then
    raise exception 'A new schedule cannot be backdated' using errcode = '22023';
  end if;
  insert into public.hr_work_schedule_versions(
    employee_uid, effective_from, required_minutes_by_weekday, created_by_uid
  ) values (
    p_employee_uid, p_effective_from, p_required_minutes_by_weekday, v_actor
  ) returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.schedule.version.created', 'hr_work_schedule_version',
    v_row.id::text, to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_save_work_schedule(text,date,jsonb) from public, anon;
grant execute on function public.hr_save_work_schedule(text,date,jsonb) to authenticated;

-- 12) Trusted online attendance capture. Locking app_users serializes each employee's
-- event stream and prevents concurrent duplicate check-ins/check-outs.
create or replace function public.hr_record_attendance_event(p_event_type text)
returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.attendance.self_record');
  v_last_type text;
  v_row public.hr_attendance_events%rowtype;
begin
  if p_event_type not in ('check_in','check_out') then
    raise exception 'Invalid attendance event type' using errcode = '22023';
  end if;
  perform 1 from public.app_users
  where firebase_uid = v_actor and is_active and role = 'member'
  for update;
  if not found then raise exception 'Active employee account required' using errcode = '42501'; end if;

  select e.event_type into v_last_type
  from public.hr_attendance_effective_events e
  where e.employee_uid = v_actor
  order by e.occurred_at desc, e.event_order desc
  limit 1;

  if v_last_type = p_event_type then
    raise exception 'Attendance events must alternate. Record the opposite event first.'
      using errcode = '23514';
  end if;

  insert into public.hr_attendance_events(employee_uid, event_type, created_by_uid)
  values (v_actor, p_event_type, v_actor)
  returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.attendance.event.recorded', 'hr_attendance_event',
    v_row.id::text, to_jsonb(v_row));
  return jsonb_build_object(
    'id', v_row.id,
    'employee_uid', v_row.employee_uid,
    'event_type', v_row.event_type,
    'occurred_at', v_row.occurred_at
  );
end
$$;
revoke all on function public.hr_record_attendance_event(text) from public, anon;
grant execute on function public.hr_record_attendance_event(text) to authenticated;

-- 13) Member correction request. The client-provided requested time is never trusted
-- as an actual event timestamp; it is only a proposed value for Owner/Admin review.
create or replace function public.hr_submit_attendance_correction(
  p_attendance_event_id uuid,
  p_requested_event_type text,
  p_requested_occurred_at timestamptz,
  p_reason text
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.attendance.correction_request');
  v_event public.hr_attendance_events%rowtype;
  v_request public.hr_attendance_correction_requests%rowtype;
begin
  if p_requested_event_type not in ('check_in','check_out')
     or p_requested_occurred_at is null
     or length(trim(coalesce(p_reason,''))) = 0 then
    raise exception 'Correction event, requested time, and reason are required'
      using errcode = '22023';
  end if;
  select * into v_event from public.hr_attendance_events
  where id = p_attendance_event_id and employee_uid = v_actor;
  if not found then raise exception 'Attendance event not found' using errcode = 'P0002'; end if;

  insert into public.hr_attendance_correction_requests(
    employee_uid, attendance_event_id, requested_event_type,
    requested_occurred_at, reason
  ) values (
    v_actor, p_attendance_event_id, p_requested_event_type,
    p_requested_occurred_at, trim(p_reason)
  ) returning * into v_request;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.attendance.correction.requested',
    'hr_attendance_correction_request', v_request.id::text, to_jsonb(v_request));
  return v_request.id;
end
$$;
revoke all on function public.hr_submit_attendance_correction(uuid,text,timestamptz,text) from public, anon;
grant execute on function public.hr_submit_attendance_correction(uuid,text,timestamptz,text) to authenticated;

-- 14) Owner/Admin review. An invalid approved timeline is never applied; reviewer must
-- reject with an explanation so the employee can submit a corrected new request.
create or replace function public.hr_review_attendance_correction(
  p_request_id uuid,
  p_decision text,
  p_reason text
) returns void
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.current_firebase_uid();
  v_request public.hr_attendance_correction_requests%rowtype;
  v_event public.hr_attendance_events%rowtype;
  v_previous_type text;
  v_previous_at timestamptz;
  v_invalid boolean;
begin
  if public.current_codex_role_key() not in ('owner','admin')
     or not public.has_codex_permission('hr.attendance.correction_review')
     or length(trim(coalesce(p_reason,''))) = 0
     or p_decision not in ('approved','rejected') then
    raise exception 'Authorized correction review and mandatory reason required'
      using errcode = '42501';
  end if;

  select * into v_request
  from public.hr_attendance_correction_requests
  where id = p_request_id
  for update;
  if not found or v_request.decision <> 'pending' then
    raise exception 'Pending attendance correction request not found' using errcode = 'P0002';
  end if;
  if not public.hr_can_view_employee(v_request.employee_uid) then
    raise exception 'Employee is outside the reviewer assignment scope' using errcode = '42501';
  end if;

  perform 1 from public.app_users
  where firebase_uid = v_request.employee_uid
  for update;

  select * into v_event from public.hr_attendance_events
  where id = v_request.attendance_event_id;
  select event_type, occurred_at into v_previous_type, v_previous_at
  from public.hr_attendance_effective_events
  where id = v_request.attendance_event_id;

  if p_decision = 'approved' then
    with proposed as (
      select
        e.event_order,
        e.id,
        case when e.id = v_request.attendance_event_id
          then v_request.requested_event_type else e.event_type end as event_type,
        case when e.id = v_request.attendance_event_id
          then v_request.requested_occurred_at else e.occurred_at end as occurred_at
      from public.hr_attendance_effective_events e
      where e.employee_uid = v_request.employee_uid
    ), sequenced as (
      select event_type,
        lag(event_type) over (order by occurred_at, event_order) as previous_type
      from proposed
    )
    select exists(
      select 1 from sequenced where event_type = previous_type
    ) into v_invalid;

    if v_invalid then
      raise exception 'This correction would break check-in/check-out order. Reject it with an explanation and ask the employee to submit a corrected request.'
        using errcode = '23514';
    end if;

    insert into public.hr_attendance_event_corrections(
      request_id, attendance_event_id, previous_event_type, previous_occurred_at,
      applied_event_type, applied_occurred_at, applied_by_uid
    ) values (
      v_request.id, v_request.attendance_event_id, v_previous_type, v_previous_at,
      v_request.requested_event_type, v_request.requested_occurred_at, v_actor
    );
  end if;

  update public.hr_attendance_correction_requests
  set decision = p_decision,
      reviewed_at = clock_timestamp(),
      reviewed_by_uid = v_actor,
      review_reason = trim(p_reason)
  where id = v_request.id;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.attendance.correction.' || p_decision,
    'hr_attendance_correction_request', v_request.id::text,
    to_jsonb(v_request),
    jsonb_build_object('decision',p_decision,'review_reason',trim(p_reason),
      'attendance_event_id',v_request.attendance_event_id));

  insert into public.notifications(recipient_uid, title, body, category)
  values (
    v_request.employee_uid,
    case when p_decision = 'approved' then 'Attendance correction approved' else 'Attendance correction rejected' end,
    case when p_decision = 'approved' then 'Your attendance correction request was approved.' else 'Your attendance correction request was rejected.' end,
    'hr'
  );
end
$$;
revoke all on function public.hr_review_attendance_correction(uuid,text,text) from public, anon;
grant execute on function public.hr_review_attendance_correction(uuid,text,text) to authenticated;

-- 15) Server-computed summaries. Complete pairs are grouped by the Cairo date of
-- check-in; cross-midnight duration remains whole and open periods are not counted.
create or replace function public.hr_get_attendance_workday_summaries(
  p_employee_uid text default null,
  p_from date default null,
  p_through date default null
) returns table (
  employee_uid text,
  work_date date,
  required_minutes integer,
  worked_seconds bigint
)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_target text := coalesce(p_employee_uid, public.current_firebase_uid());
begin
  if not public.hr_can_view_employee(v_target)
     or not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Attendance summary visibility denied' using errcode = '42501';
  end if;
  return query
  with ordered as (
    select e.*,
      lead(e.event_type) over (
        partition by e.employee_uid order by e.occurred_at, e.event_order
      ) as next_type,
      lead(e.occurred_at) over (
        partition by e.employee_uid order by e.occurred_at, e.event_order
      ) as next_at
    from public.hr_attendance_effective_events e
    where e.employee_uid = v_target
  ), daily as (
    select
      v_target as employee_uid,
      (occurred_at at time zone 'Africa/Cairo')::date as work_date,
      floor(sum(extract(epoch from (next_at - occurred_at))))::bigint as worked_seconds
    from ordered
    where event_type = 'check_in' and next_type = 'check_out'
    group by (occurred_at at time zone 'Africa/Cairo')::date
  )
  select d.employee_uid, d.work_date,
    case extract(isodow from d.work_date)::integer
      when 1 then nullif(s.required_minutes_by_weekday->>'monday','null')::integer
      when 2 then nullif(s.required_minutes_by_weekday->>'tuesday','null')::integer
      when 3 then nullif(s.required_minutes_by_weekday->>'wednesday','null')::integer
      when 4 then nullif(s.required_minutes_by_weekday->>'thursday','null')::integer
      when 5 then nullif(s.required_minutes_by_weekday->>'friday','null')::integer
      when 6 then nullif(s.required_minutes_by_weekday->>'saturday','null')::integer
      when 7 then nullif(s.required_minutes_by_weekday->>'sunday','null')::integer
    end,
    d.worked_seconds
  from daily d
  left join lateral (
    select sv.required_minutes_by_weekday
    from public.hr_work_schedule_versions sv
    where sv.employee_uid = d.employee_uid
      and sv.effective_from <= d.work_date
    order by sv.effective_from desc, sv.created_at desc
    limit 1
  ) s on true
  where (p_from is null or d.work_date >= p_from)
    and (p_through is null or d.work_date <= p_through)
  order by d.work_date desc;
end
$$;
revoke all on function public.hr_get_attendance_workday_summaries(text,date,date) from public, anon;
grant execute on function public.hr_get_attendance_workday_summaries(text,date,date) to authenticated;

-- 16) Owner-managed leave types. There is deliberately no paid flag or balance.
create or replace function public.hr_save_leave_type(
  p_leave_type_id uuid,
  p_name text,
  p_description text,
  p_is_active boolean
) returns jsonb
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.leave.types.manage');
  v_before public.hr_leave_types%rowtype;
  v_row public.hr_leave_types%rowtype;
begin
  if length(trim(coalesce(p_name,''))) = 0 then
    raise exception 'Leave type name is required' using errcode = '22023';
  end if;
  if p_leave_type_id is null then
    insert into public.hr_leave_types(name, description, is_active, created_by_uid)
    values (trim(p_name), nullif(trim(coalesce(p_description,'')),''), p_is_active, v_actor)
    returning * into v_row;
  else
    select * into v_before from public.hr_leave_types where id = p_leave_type_id for update;
    if not found then raise exception 'Leave type not found' using errcode = 'P0002'; end if;
    update public.hr_leave_types
    set name = trim(p_name),
        description = nullif(trim(coalesce(p_description,'')),''),
        is_active = p_is_active,
        updated_at = clock_timestamp()
    where id = p_leave_type_id
    returning * into v_row;
  end if;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.leave_type.saved', 'hr_leave_type', v_row.id::text,
    case when p_leave_type_id is null then null else to_jsonb(v_before) end,
    to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_save_leave_type(uuid,text,text,boolean) from public, anon;
grant execute on function public.hr_save_leave_type(uuid,text,text,boolean) to authenticated;

-- 17) Leave overlap validation uses one local Cairo calendar-minute axis and locks the
-- employee identity row so concurrent requests cannot both pass the overlap check.
create or replace function public.hr_submit_leave_request(
  p_leave_type_id uuid,
  p_period_kind text,
  p_start_date date,
  p_end_date date,
  p_start_minute_of_day integer,
  p_end_minute_of_day integer,
  p_reason text
) returns uuid
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.leave.request');
  v_type public.hr_leave_types%rowtype;
  v_start bigint;
  v_end bigint;
  v_existing_start bigint;
  v_existing_end bigint;
  v_overlap boolean;
  v_row public.hr_leave_requests%rowtype;
begin
  if length(trim(coalesce(p_reason,''))) = 0 or p_start_date is null
     or p_end_date is null or p_end_date < p_start_date then
    raise exception 'Valid leave dates and a mandatory reason are required' using errcode = '22023';
  end if;
  if p_period_kind = 'full_days' then
    if p_start_minute_of_day is not null or p_end_minute_of_day is not null then
      raise exception 'Full-day leave must not include time boundaries' using errcode = '22023';
    end if;
    v_start := (p_start_date - date '1970-01-01')::bigint * 1440;
    v_end := ((p_end_date - date '1970-01-01')::bigint + 1) * 1440;
  elsif p_period_kind = 'hourly' then
    if p_start_date <> p_end_date
       or p_start_minute_of_day not between 0 and 1439
       or p_end_minute_of_day not between 1 and 1440
       or p_start_minute_of_day >= p_end_minute_of_day then
      raise exception 'Hourly leave must be a valid same-day interval' using errcode = '22023';
    end if;
    v_start := (p_start_date - date '1970-01-01')::bigint * 1440 + p_start_minute_of_day;
    v_end := (p_start_date - date '1970-01-01')::bigint * 1440 + p_end_minute_of_day;
  else
    raise exception 'Unknown leave period kind' using errcode = '22023';
  end if;

  perform 1 from public.app_users
  where firebase_uid = v_actor and is_active and role = 'member'
  for update;
  if not found then raise exception 'Active employee account required' using errcode = '42501'; end if;

  select * into v_type from public.hr_leave_types
  where id = p_leave_type_id and is_active;
  if not found then raise exception 'Active leave type not found' using errcode = 'P0002'; end if;

  select exists (
    select 1
    from public.hr_leave_requests r
    where r.employee_uid = v_actor
      and r.decision in ('pending','approved')
      and v_start < case when r.period_kind = 'full_days'
        then ((r.end_date - date '1970-01-01')::bigint + 1) * 1440
        else (r.start_date - date '1970-01-01')::bigint * 1440 + r.end_minute_of_day end
      and case when r.period_kind = 'full_days'
        then (r.start_date - date '1970-01-01')::bigint * 1440
        else (r.start_date - date '1970-01-01')::bigint * 1440 + r.start_minute_of_day end < v_end
  ) into v_overlap;
  if v_overlap then
    raise exception 'This leave period overlaps a pending or approved request'
      using errcode = '23P01';
  end if;

  insert into public.hr_leave_requests(
    employee_uid, leave_type_id, leave_type_name_snapshot, period_kind,
    start_date, end_date, start_minute_of_day, end_minute_of_day, reason
  ) values (
    v_actor, p_leave_type_id, v_type.name, p_period_kind,
    p_start_date, p_end_date, p_start_minute_of_day, p_end_minute_of_day,
    trim(p_reason)
  ) returning * into v_row;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, after_data)
  values (v_actor, 'hr.leave.requested', 'hr_leave_request',
    v_row.id::text, to_jsonb(v_row));
  return v_row.id;
end
$$;
revoke all on function public.hr_submit_leave_request(uuid,text,date,date,integer,integer,text) from public, anon;
grant execute on function public.hr_submit_leave_request(uuid,text,date,date,integer,integer,text) to authenticated;

-- 18) Only Owner can approve/reject leave. No employee cancellation endpoint exists.
create or replace function public.hr_review_leave_request(
  p_request_id uuid,
  p_decision text,
  p_reason text
) returns void
language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.leave.review');
  v_request public.hr_leave_requests%rowtype;
begin
  if p_decision not in ('approved','rejected')
     or length(trim(coalesce(p_reason,''))) = 0 then
    raise exception 'Owner decision and mandatory reason are required' using errcode = '22023';
  end if;
  select * into v_request from public.hr_leave_requests
  where id = p_request_id
  for update;
  if not found or v_request.decision <> 'pending' then
    raise exception 'Pending leave request not found' using errcode = 'P0002';
  end if;

  update public.hr_leave_requests
  set decision = p_decision,
      reviewed_at = clock_timestamp(),
      reviewed_by_uid = v_actor,
      review_reason = trim(p_reason)
  where id = p_request_id;

  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (v_actor, 'hr.leave.' || p_decision, 'hr_leave_request',
    p_request_id::text, to_jsonb(v_request),
    jsonb_build_object('decision',p_decision,'review_reason',trim(p_reason)));

  insert into public.notifications(recipient_uid, title, body, category)
  values (
    v_request.employee_uid,
    case when p_decision = 'approved' then 'Leave request approved' else 'Leave request rejected' end,
    case when p_decision = 'approved' then 'Your leave request was approved.' else 'Your leave request was rejected.' end,
    'hr'
  );
end
$$;
revoke all on function public.hr_review_leave_request(uuid,text,text) from public, anon;
grant execute on function public.hr_review_leave_request(uuid,text,text) to authenticated;

-- 19) Document immutable / retention semantics directly on schema objects.
comment on table public.hr_attendance_events is
  'Immutable trusted UTC event stream. Never delete or rewrite original attendance events.';
comment on table public.hr_attendance_event_corrections is
  'Append-only approved corrections. Original attendance events remain preserved.';
comment on table public.hr_attendance_correction_requests is
  'Employee correction submissions and management decisions. Members have no SELECT access.';
comment on table public.hr_admin_employee_assignments is
  'Auditable many-to-many Admin-to-Member assignment history. Owner-only mutation.';
comment on table public.hr_work_schedule_versions is
  'Append-only effective-dated weekly required-minute targets. Same-day Cairo updates are allowed.';
comment on table public.hr_leave_requests is
  'Unpaid leave requests with no annual balance, no employee cancellation, and serialized overlap validation.';
comment on table public.hr_leave_types is
  'Owner-managed leave catalogue. No paid flag or employee balance is modeled.';

commit;
