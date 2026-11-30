-- CODEX Phase 60 — HR schema, RLS, and trusted RPC boundary.
-- Branch-only migration. Never apply to Production without explicit approval.
-- Existing app_users rows remain the sole employee identity. No payroll is modeled.

begin;

-- Validate all seven weekday targets without putting a subquery in a CHECK constraint.
create or replace function public.hr_is_valid_weekly_minutes(p_minutes jsonb)
returns boolean language plpgsql immutable
set search_path = pg_catalog, public
as $$
declare
  v_value jsonb;
  v_minutes integer;
begin
  if p_minutes is null then return false; end if;
  if jsonb_typeof(p_minutes) <> 'object' then return false; end if;
  if jsonb_object_length(p_minutes) <> 7 then return false; end if;
  if not (p_minutes ?& array['monday','tuesday','wednesday','thursday','friday','saturday','sunday']) then
    return false;
  end if;
  for v_value in select value from jsonb_each(p_minutes) loop
    if v_value = 'null'::jsonb then continue; end if;
    if jsonb_typeof(v_value) <> 'number' or (v_value #>> '{}') !~ '^[0-9]+$' then
      return false;
    end if;
    begin
      v_minutes := (v_value #>> '{}')::integer;
    exception when others then
      return false;
    end;
    if v_minutes < 1 or v_minutes > 1440 then return false; end if;
  end loop;
  return true;
end
$$;
revoke all on function public.hr_is_valid_weekly_minutes(jsonb) from public, anon;
grant execute on function public.hr_is_valid_weekly_minutes(jsonb) to authenticated;

-- Permission keys are action gates only; they never widen the row-visibility ceiling.
insert into public.permissions(permission_key, description) values
 ('hr.employees.view','عرض الموظفين ضمن نطاق HR المسموح'),
 ('hr.employees.manage','إدارة بيانات الموظفين'),
 ('hr.assignments.manage','إدارة تعيين الموظفين للمسؤولين'),
 ('hr.schedules.view','عرض جداول ساعات العمل'),
 ('hr.schedules.manage','إدارة أهداف ساعات العمل الأسبوعية'),
 ('hr.attendance.view','عرض سجلات الحضور ضمن النطاق'),
 ('hr.attendance.self_record','تسجيل الموظف حضوره وانصرافه'),
 ('hr.attendance.correction_request','طلب تصحيح حدث حضور'),
 ('hr.attendance.correction_review','مراجعة طلبات تصحيح الحضور'),
 ('hr.leave.view','عرض سجلات الإجازات ضمن النطاق'),
 ('hr.leave.request','تقديم طلب إجازة'),
 ('hr.leave.types.manage','إدارة أنواع الإجازات'),
 ('hr.leave.review','اعتماد أو رفض طلبات الإجازات')
on conflict (permission_key) do update set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
select r.role_key, p.permission_key,
  case
    when r.role_key = 'owner' then true
    when r.role_key = 'admin' then p.permission_key in (
      'hr.employees.view','hr.schedules.view','hr.attendance.view',
      'hr.attendance.correction_review','hr.leave.view'
    )
    when r.role_key = 'member' then p.permission_key in (
      'hr.schedules.view','hr.attendance.view','hr.attendance.self_record',
      'hr.attendance.correction_request','hr.leave.view','hr.leave.request'
    )
    else false
  end
from public.roles r cross join public.permissions p
where p.permission_key like 'hr.%'
on conflict (role_key, permission_key) do update set is_allowed = excluded.is_allowed;

-- Only explicitly enrolled Member accounts are HR employees. Assignments are many-to-many.
-- HR enrollment is a 1:1 profile marker on an existing Member login.
-- Not every CODEX Member is automatically an HR employee.
create table if not exists public.hr_employee_profiles (
  employee_uid text primary key references public.app_users(firebase_uid),
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  archived_at timestamptz,
  archive_reason text
);
create index if not exists idx_hr_employee_profiles_active
  on public.hr_employee_profiles(employee_uid) where archived_at is null;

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
  on public.hr_admin_employee_assignments(admin_uid,employee_uid) where revoked_at is null;
create index if not exists idx_hr_assignment_employee
  on public.hr_admin_employee_assignments(employee_uid,admin_uid) where revoked_at is null;
create index if not exists idx_hr_assignment_admin
  on public.hr_admin_employee_assignments(admin_uid,assigned_at desc);

-- Weekly required minutes; null means rest day. Same-Cairo-day versions are retained.
create table if not exists public.hr_work_schedule_versions (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  effective_from date not null,
  required_minutes_by_weekday jsonb not null
    check (public.hr_is_valid_weekly_minutes(required_minutes_by_weekday)),
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp()
);
create index if not exists idx_hr_schedule_effective
  on public.hr_work_schedule_versions(employee_uid,effective_from desc,created_at desc);

-- Immutable attendance event stream. Database time is the sole timestamp authority.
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
  on public.hr_attendance_events(employee_uid,event_order desc);
create index if not exists idx_hr_attendance_employee_time
  on public.hr_attendance_events(employee_uid,occurred_at desc);

-- Correction requests never mutate the original event.
create table if not exists public.hr_attendance_correction_requests (
  id uuid primary key default gen_random_uuid(),
  employee_uid text not null references public.app_users(firebase_uid),
  attendance_event_id uuid not null references public.hr_attendance_events(id),
  requested_event_type text not null check (requested_event_type in ('check_in','check_out')),
  requested_occurred_at timestamptz not null,
  reason text not null check (length(trim(reason)) > 0),
  decision text not null default 'pending' check (decision in ('pending','approved','rejected','revision_requested')),
  submitted_at timestamptz not null default clock_timestamp(),
  reviewed_at timestamptz,
  reviewed_by_uid text references public.app_users(firebase_uid),
  review_reason text,
  check (
    (decision = 'pending' and reviewed_at is null and reviewed_by_uid is null)
    or (decision <> 'pending' and reviewed_at is not null
      and reviewed_by_uid is not null and length(trim(coalesce(review_reason,''))) > 0)
  )
);
create unique index if not exists uq_hr_pending_correction_per_event
  on public.hr_attendance_correction_requests(attendance_event_id) where decision = 'pending';
create index if not exists idx_hr_correction_queue
  on public.hr_attendance_correction_requests(decision,submitted_at) where decision = 'pending';

create table if not exists public.hr_attendance_event_corrections (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique references public.hr_attendance_correction_requests(id),
  attendance_event_id uuid not null references public.hr_attendance_events(id),
  previous_event_type text not null check (previous_event_type in ('check_in','check_out')),
  previous_occurred_at timestamptz not null,
  applied_event_type text not null check (applied_event_type in ('check_in','check_out')),
  applied_occurred_at timestamptz not null,
  applied_by_uid text not null references public.app_users(firebase_uid),
  applied_at timestamptz not null default clock_timestamp()
);
create index if not exists idx_hr_applied_corrections_event
  on public.hr_attendance_event_corrections(attendance_event_id,applied_at desc);

-- Explicit caller-scoped predicate used by policies and safe views.
create or replace function public.hr_can_view_employee(p_employee_uid text)
returns boolean language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.current_firebase_uid();
  v_role text := public.current_codex_role_key();
begin
  if v_actor is null or p_employee_uid is null then return false; end if;
  if not exists (select 1 from public.hr_employee_profiles p where p.employee_uid = p_employee_uid) then return false; end if;
  if v_role = 'owner' then return true; end if;
  if v_role = 'member' then return v_actor = p_employee_uid; end if;
  if v_role = 'admin' then
    return exists (
      select 1 from public.hr_admin_employee_assignments a
      where a.admin_uid = v_actor and a.employee_uid = p_employee_uid
        and a.revoked_at is null
    );
  end if;
  return false;
end
$$;
revoke all on function public.hr_can_view_employee(text) from public, anon;
grant execute on function public.hr_can_view_employee(text) to authenticated;

-- Only effective attendance fields are exposed. Original values and reviewer details
-- remain in protected tables and are never returned through this view.
create or replace view public.hr_attendance_effective_events
with (security_invoker = false)
as
select e.id,e.event_order,e.employee_uid,
  coalesce(c.applied_event_type,e.event_type) as event_type,
  coalesce(c.applied_occurred_at,e.occurred_at) as occurred_at,
  to_char(coalesce(c.applied_occurred_at,e.occurred_at) at time zone 'Africa/Cairo',
    'YYYY-MM-DD HH24:MI:SS') as cairo_display_time
from public.hr_attendance_events e
left join lateral (
  select c1.applied_event_type,c1.applied_occurred_at
  from public.hr_attendance_event_corrections c1
  where c1.attendance_event_id = e.id
  order by c1.applied_at desc limit 1
) c on true
where public.has_codex_permission('hr.attendance.view')
  and public.hr_can_view_employee(e.employee_uid);

create or replace view public.hr_attendance_periods
with (security_invoker = true)
as
with ordered as (
  select e.*,
    lead(e.event_type) over (partition by e.employee_uid order by e.occurred_at,e.event_order) as next_event_type,
    lead(e.occurred_at) over (partition by e.employee_uid order by e.occurred_at,e.event_order) as next_occurred_at,
    lead(e.id) over (partition by e.employee_uid order by e.occurred_at,e.event_order) as next_event_id
  from public.hr_attendance_effective_events e
)
select id as check_in_event_id,employee_uid,occurred_at as check_in_at,
  cairo_display_time as check_in_cairo_time,
  case when next_event_type = 'check_out' then next_event_id end as check_out_event_id,
  case when next_event_type = 'check_out' then next_occurred_at end as check_out_at,
  case when next_event_type = 'check_out'
    then floor(extract(epoch from (next_occurred_at-occurred_at)))::bigint else null end as worked_seconds,
  (next_event_type is distinct from 'check_out') as is_open,
  (next_event_type is distinct from 'check_out'
    and now()-occurred_at >= interval '12 hours') as needs_management_review
from ordered where event_type = 'check_in';

-- Leave catalogue is Owner-managed. There is no paid flag or balance column.
create table if not exists public.hr_leave_types (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  description text,
  is_active boolean not null default true,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);
create unique index if not exists uq_hr_leave_type_name on public.hr_leave_types(lower(name));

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
  decision text not null default 'pending' check (decision in ('pending','approved','rejected')),
  submitted_at timestamptz not null default clock_timestamp(),
  reviewed_at timestamptz,
  reviewed_by_uid text references public.app_users(firebase_uid),
  review_reason text,
  check (end_date >= start_date),
  check (
    (period_kind = 'full_days' and start_minute_of_day is null and end_minute_of_day is null)
    or (period_kind = 'hourly' and start_date = end_date
      and start_minute_of_day between 0 and 1439
      and end_minute_of_day between 1 and 1440
      and start_minute_of_day < end_minute_of_day)
  ),
  check (
    (decision = 'pending' and reviewed_at is null and reviewed_by_uid is null)
    or (decision <> 'pending' and reviewed_at is not null
      and reviewed_by_uid is not null and length(trim(coalesce(review_reason,''))) > 0)
  )
);
create index if not exists idx_hr_leave_employee_history
  on public.hr_leave_requests(employee_uid,submitted_at desc);
create index if not exists idx_hr_leave_review_queue
  on public.hr_leave_requests(decision,submitted_at) where decision = 'pending';

-- Trusted role/permission assertions. Actor identity always comes from auth context.
create or replace function public.hr_assert_owner(p_permission text)
returns text language plpgsql stable security definer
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
returns text language plpgsql stable security definer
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

-- RLS on every HR table. Child rows are scoped through their employee identity.
alter table public.hr_employee_profiles enable row level security;
alter table public.hr_admin_employee_assignments enable row level security;
alter table public.hr_work_schedule_versions enable row level security;
alter table public.hr_attendance_events enable row level security;
alter table public.hr_attendance_correction_requests enable row level security;
alter table public.hr_attendance_event_corrections enable row level security;
alter table public.hr_leave_types enable row level security;
alter table public.hr_leave_requests enable row level security;

create policy hr_employee_profiles_read_scoped
on public.hr_employee_profiles for select to authenticated
using (public.current_codex_role_key() = 'owner'
  or employee_uid = public.current_firebase_uid()
  or (public.current_codex_role_key() = 'admin'
    and public.has_codex_permission('hr.employees.view')
    and public.hr_can_view_employee(employee_uid)));

create policy hr_assignments_read_owner_or_assigned_admin
on public.hr_admin_employee_assignments for select to authenticated
using (public.current_codex_role_key() = 'owner');

create policy hr_schedules_read_scoped
on public.hr_work_schedule_versions for select to authenticated
using (public.has_codex_permission('hr.schedules.view') and public.hr_can_view_employee(employee_uid));

create policy hr_attendance_read_scoped
on public.hr_attendance_events for select to authenticated
using (public.has_codex_permission('hr.attendance.view') and public.hr_can_view_employee(employee_uid));

create policy hr_correction_requests_read_management
on public.hr_attendance_correction_requests for select to authenticated
using (public.current_codex_role_key() in ('owner','admin')
  and public.has_codex_permission('hr.attendance.correction_review')
  and public.has_codex_permission('hr.attendance.view')
  and public.hr_can_view_employee(employee_uid));

create policy hr_applied_corrections_read_management
on public.hr_attendance_event_corrections for select to authenticated
using (exists (
  select 1 from public.hr_attendance_correction_requests r
  where r.id = request_id
    and public.current_codex_role_key() in ('owner','admin')
    and public.has_codex_permission('hr.attendance.correction_review')
    and public.has_codex_permission('hr.attendance.view')
    and public.hr_can_view_employee(r.employee_uid)
));

create policy hr_leave_types_read_active
on public.hr_leave_types for select to authenticated
using (public.current_firebase_uid() is not null
  and (public.current_codex_role_key() = 'owner'
    or (is_active and public.current_codex_role_key() = 'admin'
      and public.has_codex_permission('hr.leave.view'))
    or (is_active and public.current_codex_role_key() = 'member'
      and (public.has_codex_permission('hr.leave.view')
        or public.has_codex_permission('hr.leave.request')))));

create policy hr_leave_requests_read_scoped
on public.hr_leave_requests for select to authenticated
using (public.has_codex_permission('hr.leave.view') and public.hr_can_view_employee(employee_uid));

-- Clients use scoped read RPCs only; no direct Data API access to HR base tables or views.
revoke all on public.hr_employee_profiles,public.hr_admin_employee_assignments,
  public.hr_work_schedule_versions,public.hr_attendance_events,
  public.hr_attendance_correction_requests,public.hr_attendance_event_corrections,
  public.hr_leave_types,public.hr_leave_requests,public.hr_attendance_effective_events,
  public.hr_attendance_periods from public,anon,authenticated;

-- Owner enrolls an existing Member account; no duplicate login identity is created.
create or replace function public.hr_enroll_employee(p_employee_uid text)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $hr$
declare
  v_actor text := public.hr_assert_owner('hr.employees.manage');
  v_profile public.hr_employee_profiles%rowtype;
begin
  if not exists(select 1 from public.app_users
    where firebase_uid=p_employee_uid and role='member' and is_active) then
    raise exception 'HR employee must be an active Member login' using errcode='22023';
  end if;
  insert into public.hr_employee_profiles(employee_uid,created_by_uid)
  values(p_employee_uid,v_actor)
  on conflict(employee_uid) do update set archived_at=null,archive_reason=null
  returning * into v_profile;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,after_data)
  values(v_actor,'hr.employee.enrolled','hr_employee_profile',p_employee_uid,to_jsonb(v_profile));
  return to_jsonb(v_profile);
end
$hr$;
revoke all on function public.hr_enroll_employee(text) from public,anon;
grant execute on function public.hr_enroll_employee(text) to authenticated;

create or replace function public.hr_archive_employee(p_employee_uid text,p_reason text)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $hr$
declare
  v_actor text := public.hr_assert_owner('hr.employees.manage');
  v_before public.hr_employee_profiles%rowtype;
  v_now timestamptz := clock_timestamp();
begin
  if length(trim(coalesce(p_reason,'')))=0 then
    raise exception 'Archive reason is required' using errcode='22023';
  end if;
  select * into v_before from public.hr_employee_profiles
  where employee_uid=p_employee_uid and archived_at is null for update;
  if not found then raise exception 'Active HR employee not found' using errcode='P0002'; end if;
  update public.hr_employee_profiles set archived_at=v_now,archive_reason=trim(p_reason)
  where employee_uid=p_employee_uid;
  with revoked as (
    update public.hr_admin_employee_assignments set revoked_at=v_now
    where employee_uid=p_employee_uid and revoked_at is null
    returning id,admin_uid,employee_uid,assigned_by_uid,assigned_at,revoked_at
  )
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
  select v_actor,'hr.assignment.revoked_by_employee_archive','hr_admin_employee_assignment',
    id::text,jsonb_build_object('admin_uid',admin_uid,'employee_uid',employee_uid,
      'assigned_by_uid',assigned_by_uid,'assigned_at',assigned_at),to_jsonb(revoked)
  from revoked;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
  values(v_actor,'hr.employee.archived','hr_employee_profile',p_employee_uid,to_jsonb(v_before),
    jsonb_build_object('archived_at',v_now,'archive_reason',trim(p_reason)));
end
$hr$;
revoke all on function public.hr_archive_employee(text,text) from public,anon;
grant execute on function public.hr_archive_employee(text,text) to authenticated;

-- Employee directory is a read-only projection of existing Member app_users.
create or replace function public.hr_get_employees()
returns table(firebase_uid text,full_name text,email text,job_title text,department text,is_active boolean)
language sql stable security definer
set search_path = pg_catalog, public
as $$
  select u.firebase_uid,u.full_name,u.email,u.job_title,u.department,u.is_active
  from public.app_users u
  join public.hr_employee_profiles p on p.employee_uid = u.firebase_uid
  where u.role = 'member' and p.archived_at is null
    and public.hr_can_view_employee(u.firebase_uid)
    and (public.current_codex_role_key() = 'member'
      or public.has_codex_permission('hr.employees.view'))
  order by u.full_name
$$;
revoke all on function public.hr_get_employees() from public,anon;
grant execute on function public.hr_get_employees() to authenticated;


-- Data API reads go through scoped RPCs rather than exposing new HR tables/views.
create or replace function public.hr_get_admin_assignments()
returns table(id uuid,admin_uid text,employee_uid text,assigned_by_uid text,assigned_at timestamptz,revoked_at timestamptz)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $hr$
begin
  perform public.hr_assert_owner('hr.assignments.manage');
  return query
  select a.id,a.admin_uid,a.employee_uid,a.assigned_by_uid,a.assigned_at,a.revoked_at
  from public.hr_admin_employee_assignments a
  order by a.assigned_at desc;
end
$hr$;
revoke all on function public.hr_get_admin_assignments() from public,anon;
grant execute on function public.hr_get_admin_assignments() to authenticated;

create or replace function public.hr_get_attendance_events(p_employee_uid text default null)
returns table(id uuid,event_order bigint,employee_uid text,event_type text,occurred_at timestamptz,cairo_display_time text)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $hr$
begin
  if not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Attendance view permission required' using errcode='42501';
  end if;
  if p_employee_uid is not null and not public.hr_can_view_employee(p_employee_uid) then
    raise exception 'Employee is outside attendance scope' using errcode='42501';
  end if;
  return query
  select e.id,e.event_order,e.employee_uid,e.event_type,e.occurred_at,e.cairo_display_time
  from public.hr_attendance_effective_events e
  where p_employee_uid is null or e.employee_uid=p_employee_uid
  order by e.occurred_at,e.event_order;
end
$hr$;
revoke all on function public.hr_get_attendance_events(text) from public,anon;
grant execute on function public.hr_get_attendance_events(text) to authenticated;

create or replace function public.hr_get_attendance_periods(p_employee_uid text default null)
returns table(check_in_event_id uuid,employee_uid text,check_in_at timestamptz,
  check_in_cairo_time text,check_out_event_id uuid,check_out_at timestamptz,worked_seconds bigint,
  is_open boolean,needs_management_review boolean)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $hr$
begin
  if not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Attendance view permission required' using errcode='42501';
  end if;
  if p_employee_uid is not null and not public.hr_can_view_employee(p_employee_uid) then
    raise exception 'Employee is outside attendance scope' using errcode='42501';
  end if;
  return query
  select p.check_in_event_id,p.employee_uid,p.check_in_at,p.check_in_cairo_time,
    p.check_out_event_id,p.check_out_at,p.worked_seconds,p.is_open,p.needs_management_review
  from public.hr_attendance_periods p
  where p_employee_uid is null or p.employee_uid=p_employee_uid
  order by p.check_in_at desc;
end
$hr$;
revoke all on function public.hr_get_attendance_periods(text) from public,anon;
grant execute on function public.hr_get_attendance_periods(text) to authenticated;

create or replace function public.hr_get_attendance_correction_queue()
returns table(id uuid,employee_uid text,attendance_event_id uuid,requested_event_type text,
  requested_occurred_at timestamptz,requested_cairo_time text,reason text,submitted_at timestamptz,decision text)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $hr$
begin
  if public.current_codex_role_key() not in ('owner','admin')
     or not public.has_codex_permission('hr.attendance.correction_review')
     or not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Correction review permission required' using errcode='42501';
  end if;
  return query
  select r.id,r.employee_uid,r.attendance_event_id,r.requested_event_type,
    r.requested_occurred_at,
    to_char(r.requested_occurred_at at time zone 'Africa/Cairo','YYYY-MM-DD HH24:MI:SS'),
    r.reason,r.submitted_at,r.decision
  from public.hr_attendance_correction_requests r
  where r.decision='pending' and public.hr_can_view_employee(r.employee_uid)
  order by r.submitted_at;
end
$hr$;
revoke all on function public.hr_get_attendance_correction_queue() from public,anon;
grant execute on function public.hr_get_attendance_correction_queue() to authenticated;

create or replace function public.hr_get_leave_types(p_include_inactive boolean default false)
returns table(id uuid,name text,description text,is_active boolean,created_by_uid text,
  created_at timestamptz,updated_at timestamptz)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $hr$
declare v_role text := public.current_codex_role_key();
begin
  if v_role is null or (
    v_role='admin' and not public.has_codex_permission('hr.leave.view')
  ) or (
    v_role='member' and not (
      public.has_codex_permission('hr.leave.view')
      and public.has_codex_permission('hr.leave.request')
    )
  ) or v_role not in ('owner','admin','member') then
    raise exception 'Leave catalogue permission required' using errcode='42501';
  end if;
  if v_role='member' and not exists(
    select 1 from public.hr_employee_profiles p
    where p.employee_uid=public.current_firebase_uid() and p.archived_at is null
  ) then
    return;
  end if;
  return query
  select t.id,t.name,t.description,t.is_active,t.created_by_uid,t.created_at,t.updated_at
  from public.hr_leave_types t
  where t.is_active or (v_role='owner' and coalesce(p_include_inactive,false))
  order by t.name;
end
$hr$;
revoke all on function public.hr_get_leave_types(boolean) from public,anon;
grant execute on function public.hr_get_leave_types(boolean) to authenticated;

create or replace function public.hr_get_leave_history(p_employee_uid text default null)
returns table(id uuid,employee_uid text,leave_type_id uuid,leave_type_name_snapshot text,
  period_kind text,start_date date,end_date date,start_minute_of_day integer,
  end_minute_of_day integer,reason text,decision text,submitted_at timestamptz,
  reviewed_at timestamptz,reviewed_by_uid text,review_reason text)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $hr$
declare v_target text := p_employee_uid;
begin
  if not public.has_codex_permission('hr.leave.view') then
    raise exception 'Leave view permission required' using errcode='42501';
  end if;
  if v_target is not null and not public.hr_can_view_employee(v_target) then
    raise exception 'Employee is outside leave scope' using errcode='42501';
  end if;
  return query
  select r.id,r.employee_uid,r.leave_type_id,r.leave_type_name_snapshot,
    r.period_kind,r.start_date,r.end_date,r.start_minute_of_day,r.end_minute_of_day,
    r.reason,r.decision,r.submitted_at,r.reviewed_at,r.reviewed_by_uid,r.review_reason
  from public.hr_leave_requests r
  where (v_target is null or r.employee_uid=v_target)
    and public.hr_can_view_employee(r.employee_uid)
  order by r.submitted_at desc;
end
$hr$;
revoke all on function public.hr_get_leave_history(text) from public,anon;
grant execute on function public.hr_get_leave_history(text) to authenticated;

-- Owner-only assignment management. An employee can have several Admins.
create or replace function public.hr_assign_employee_to_admin(p_admin_uid text,p_employee_uid text)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.assignments.manage');
  v_row public.hr_admin_employee_assignments%rowtype;
begin
  if not exists(select 1 from public.app_users where firebase_uid=p_admin_uid and role='admin' and is_active) then
    raise exception 'Target Admin must be active' using errcode='22023';
  end if;
  if not exists(select 1 from public.app_users u join public.hr_employee_profiles p on p.employee_uid=u.firebase_uid
    where u.firebase_uid=p_employee_uid and u.role='member' and u.is_active and p.archived_at is null) then
    raise exception 'Target employee must be an active enrolled Member' using errcode='22023';
  end if;
  select * into v_row from public.hr_admin_employee_assignments
  where admin_uid=p_admin_uid and employee_uid=p_employee_uid and revoked_at is null for update;
  if found then return to_jsonb(v_row); end if;
  insert into public.hr_admin_employee_assignments(admin_uid,employee_uid,assigned_by_uid)
  values(p_admin_uid,p_employee_uid,v_actor) returning * into v_row;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,after_data)
  values(v_actor,'hr.assignment.created','hr_admin_employee_assignment',v_row.id::text,to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_assign_employee_to_admin(text,text) from public,anon;
grant execute on function public.hr_assign_employee_to_admin(text,text) to authenticated;

create or replace function public.hr_revoke_admin_employee_assignment(p_assignment_id uuid)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.assignments.manage');
  v_before public.hr_admin_employee_assignments%rowtype;
  v_now timestamptz := clock_timestamp();
begin
  select * into v_before from public.hr_admin_employee_assignments
  where id=p_assignment_id and revoked_at is null for update;
  if not found then raise exception 'Active assignment not found' using errcode='P0002'; end if;
  update public.hr_admin_employee_assignments set revoked_at=v_now where id=p_assignment_id;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
  values(v_actor,'hr.assignment.revoked','hr_admin_employee_assignment',p_assignment_id::text,
    to_jsonb(v_before),jsonb_build_object('revoked_at',v_now));
end
$$;
revoke all on function public.hr_revoke_admin_employee_assignment(uuid) from public,anon;
grant execute on function public.hr_revoke_admin_employee_assignment(uuid) to authenticated;

-- Current schedule read; null/empty means Owner has not configured one yet.
create or replace function public.hr_get_work_schedule(p_employee_uid text default null)
returns table(employee_uid text,effective_from date,required_minutes_by_weekday jsonb)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $$
declare v_target text := coalesce(p_employee_uid,public.current_firebase_uid());
begin
  if not public.hr_can_view_employee(v_target)
     or not public.has_codex_permission('hr.schedules.view') then
    raise exception 'Schedule visibility denied' using errcode='42501';
  end if;
  return query
  select s.employee_uid,s.effective_from,s.required_minutes_by_weekday
  from public.hr_work_schedule_versions s
  where s.employee_uid=v_target and s.effective_from <= (now() at time zone 'Africa/Cairo')::date
  order by s.effective_from desc,s.created_at desc limit 1;
end
$$;
revoke all on function public.hr_get_work_schedule(text) from public,anon;
grant execute on function public.hr_get_work_schedule(text) to authenticated;

create or replace function public.hr_save_work_schedule(
  p_employee_uid text,p_effective_from date,p_required_minutes_by_weekday jsonb
) returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.schedules.manage');
  v_row public.hr_work_schedule_versions%rowtype;
begin
  if not exists(select 1 from public.app_users u join public.hr_employee_profiles p on p.employee_uid=u.firebase_uid
    where u.firebase_uid=p_employee_uid and u.role='member' and u.is_active and p.archived_at is null) then
    raise exception 'Schedule target must be an active enrolled Member' using errcode='22023';
  end if;
  if p_effective_from is null or p_effective_from < (now() at time zone 'Africa/Cairo')::date then
    raise exception 'A schedule version cannot be backdated' using errcode='22023';
  end if;
  insert into public.hr_work_schedule_versions(employee_uid,effective_from,required_minutes_by_weekday,created_by_uid)
  values(p_employee_uid,p_effective_from,p_required_minutes_by_weekday,v_actor) returning * into v_row;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,after_data)
  values(v_actor,'hr.schedule.version.created','hr_work_schedule_version',v_row.id::text,to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_save_work_schedule(text,date,jsonb) from public,anon;
grant execute on function public.hr_save_work_schedule(text,date,jsonb) to authenticated;

-- Online self-service only. Locking app_users serializes concurrent event submissions.
create or replace function public.hr_record_attendance_event(p_event_type text)
returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.attendance.self_record');
  v_last_type text;
  v_row public.hr_attendance_events%rowtype;
begin
  if p_event_type is null or p_event_type not in ('check_in','check_out') then
    raise exception 'Invalid attendance event type' using errcode='22023';
  end if;
  perform 1 from public.app_users where firebase_uid=v_actor and is_active and role='member' for update;
  if not found then raise exception 'Active employee account required' using errcode='42501'; end if;
  if not exists(select 1 from public.hr_employee_profiles
    where employee_uid=v_actor and archived_at is null) then
    raise exception 'This account is not an active HR employee' using errcode='42501';
  end if;
  if not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Attendance view permission is required for self-recording' using errcode='42501';
  end if;
  if not exists(select 1 from public.hr_work_schedule_versions
    where employee_uid=v_actor and effective_from <= (now() at time zone 'Africa/Cairo')::date) then
    raise exception 'Owner must configure the employee schedule before attendance can be recorded.'
      using errcode='23514';
  end if;
  select e.event_type into v_last_type from public.hr_attendance_effective_events e
  where e.employee_uid=v_actor order by e.occurred_at desc,e.event_order desc limit 1;
  if v_last_type is null and p_event_type <> 'check_in' then
    raise exception 'The first attendance event must be check-in.' using errcode='23514';
  end if;
  if v_last_type = p_event_type then
    raise exception 'Attendance events must alternate. Record the opposite event first.' using errcode='23514';
  end if;
  insert into public.hr_attendance_events(employee_uid,event_type,created_by_uid)
  values(v_actor,p_event_type,v_actor) returning * into v_row;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,after_data)
  values(v_actor,'hr.attendance.event.recorded','hr_attendance_event',v_row.id::text,to_jsonb(v_row));
  return jsonb_build_object('id',v_row.id,'employee_uid',v_row.employee_uid,
    'event_type',v_row.event_type,'occurred_at',v_row.occurred_at);
end
$$;
revoke all on function public.hr_record_attendance_event(text) from public,anon;
grant execute on function public.hr_record_attendance_event(text) to authenticated;

create or replace function public.hr_submit_attendance_correction(
  p_attendance_event_id uuid,p_requested_event_type text,p_requested_occurred_at timestamptz,p_reason text
) returns uuid language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.attendance.correction_request');
  v_request public.hr_attendance_correction_requests%rowtype;
begin
  if p_requested_event_type is null or p_requested_event_type not in ('check_in','check_out')
     or p_requested_occurred_at is null or p_requested_occurred_at>clock_timestamp()
     or length(trim(coalesce(p_reason,'')))=0 then
    raise exception 'Correction event, requested time, and reason are required' using errcode='22023';
  end if;
  if not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Attendance view permission is required to request correction' using errcode='42501';
  end if;
  if not exists(select 1 from public.hr_employee_profiles
    where employee_uid=v_actor and archived_at is null) then
    raise exception 'This account is not an active HR employee' using errcode='42501';
  end if;
  if not exists(select 1 from public.hr_attendance_events
    where id=p_attendance_event_id and employee_uid=v_actor) then
    raise exception 'Attendance event not found' using errcode='P0002';
  end if;
  insert into public.hr_attendance_correction_requests(
    employee_uid,attendance_event_id,requested_event_type,requested_occurred_at,reason
  ) values(v_actor,p_attendance_event_id,p_requested_event_type,p_requested_occurred_at,trim(p_reason))
  returning * into v_request;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,after_data)
  values(v_actor,'hr.attendance.correction.requested','hr_attendance_correction_request',
    v_request.id::text,to_jsonb(v_request));
  return v_request.id;
end
$$;
revoke all on function public.hr_submit_attendance_correction(uuid,text,timestamptz,text) from public,anon;
grant execute on function public.hr_submit_attendance_correction(uuid,text,timestamptz,text) to authenticated;

-- Invalid timeline corrections are never applied. Reviewer rejects with an explanation;
-- the employee can then submit a corrected new request.
create or replace function public.hr_review_attendance_correction(
  p_request_id uuid,p_decision text,p_reason text
) returns void language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.current_firebase_uid();
  v_request public.hr_attendance_correction_requests%rowtype;
  v_correction public.hr_attendance_event_corrections%rowtype;
  v_previous_type text;
  v_previous_at timestamptz;
  v_invalid boolean;
begin
  if public.current_codex_role_key() not in ('owner','admin')
     or not public.has_codex_permission('hr.attendance.correction_review')
     or not public.has_codex_permission('hr.attendance.view')
     or p_decision is null or p_decision not in ('approved','rejected','revision_requested')
     or length(trim(coalesce(p_reason,'')))=0 then
    raise exception 'Authorized correction review and mandatory reason required' using errcode='42501';
  end if;
  select * into v_request from public.hr_attendance_correction_requests
  where id=p_request_id for update;
  if not found or v_request.decision <> 'pending' then
    raise exception 'Pending correction request not found' using errcode='P0002';
  end if;
  if not public.hr_can_view_employee(v_request.employee_uid) then
    raise exception 'Employee is outside reviewer assignment scope' using errcode='42501';
  end if;
  perform 1 from public.app_users where firebase_uid=v_request.employee_uid for update;
  select event_type,occurred_at into v_previous_type,v_previous_at
  from public.hr_attendance_effective_events where id=v_request.attendance_event_id;

  if p_decision='approved' then
    with proposed as (
      select e.event_order,e.id,
        case when e.id=v_request.attendance_event_id then v_request.requested_event_type else e.event_type end as event_type,
        case when e.id=v_request.attendance_event_id then v_request.requested_occurred_at else e.occurred_at end as occurred_at
      from public.hr_attendance_effective_events e where e.employee_uid=v_request.employee_uid
    ), sequenced as (
      select event_type,lag(event_type) over(order by occurred_at,event_order) as previous_type from proposed
    )
    select exists(
      select 1 from sequenced
      where event_type=previous_type
         or (previous_type is null and event_type <> 'check_in')
    ) into v_invalid;
    if v_invalid then
      raise exception 'Correction breaks check-in/check-out order. Use revision_requested to ask the employee for a corrected submission.'
        using errcode='23514';
    end if;
    insert into public.hr_attendance_event_corrections(
      request_id,attendance_event_id,previous_event_type,previous_occurred_at,
      applied_event_type,applied_occurred_at,applied_by_uid
    ) values(v_request.id,v_request.attendance_event_id,v_previous_type,v_previous_at,
      v_request.requested_event_type,v_request.requested_occurred_at,v_actor)
      returning * into v_correction;
  end if;

  update public.hr_attendance_correction_requests
  set decision=p_decision,reviewed_at=clock_timestamp(),reviewed_by_uid=v_actor,review_reason=trim(p_reason)
  where id=v_request.id;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
  values(v_actor,'hr.attendance.correction.'||p_decision,'hr_attendance_correction_request',
    v_request.id::text,to_jsonb(v_request),
    jsonb_build_object('decision',p_decision,'review_reason',trim(p_reason),
      'applied_correction',case when p_decision='approved' then to_jsonb(v_correction) else null end));
  insert into public.notifications(recipient_uid,title,body,category)
  values(v_request.employee_uid,
    case p_decision
      when 'approved' then 'تم اعتماد تصحيح الحضور | Attendance correction approved'
      when 'revision_requested' then 'مطلوب تصحيح طلب الحضور | Attendance correction revision requested'
      else 'تم رفض تصحيح الحضور | Attendance correction rejected' end,
    case p_decision
      when 'approved' then 'تم اعتماد طلب تصحيح الحضور الخاص بك. | Your attendance correction request was approved.'
      when 'revision_requested' then 'يرجى تقديم طلب تصحيح جديد. | Please submit a corrected attendance request.'
      else 'تم رفض طلب تصحيح الحضور الخاص بك. | Your attendance correction request was rejected.' end,
    'hr');
end
$$;
revoke all on function public.hr_review_attendance_correction(uuid,text,text) from public,anon;
grant execute on function public.hr_review_attendance_correction(uuid,text,text) to authenticated;

-- Completed pairs are grouped by Cairo check-in date; overnight durations are not split.
create or replace function public.hr_get_attendance_workday_summaries(
  p_employee_uid text default null,p_from date default null,p_through date default null
) returns table(employee_uid text,work_date date,required_minutes integer,worked_seconds bigint)
language plpgsql stable security definer
set search_path = pg_catalog, public
as $hr$
begin
  if not public.has_codex_permission('hr.attendance.view') then
    raise exception 'Attendance summary visibility denied' using errcode='42501';
  end if;
  if p_employee_uid is not null and not public.hr_can_view_employee(p_employee_uid) then
    raise exception 'Employee is outside attendance scope' using errcode='42501';
  end if;
  return query
  with scoped_employees as (
    select p.employee_uid
    from public.hr_employee_profiles p
    where (p_employee_uid is null or p.employee_uid=p_employee_uid)
      and public.hr_can_view_employee(p.employee_uid)
  ), ordered as (
    select e.*,
      lead(e.event_type) over(partition by e.employee_uid order by e.occurred_at,e.event_order) as next_type,
      lead(e.occurred_at) over(partition by e.employee_uid order by e.occurred_at,e.event_order) as next_at
    from public.hr_attendance_effective_events e
    join scoped_employees se on se.employee_uid=e.employee_uid
  ), daily as (
    select employee_uid,(occurred_at at time zone 'Africa/Cairo')::date as work_date,
      floor(sum(extract(epoch from (next_at-occurred_at))))::bigint as worked_seconds
    from ordered where event_type='check_in' and next_type='check_out'
    group by employee_uid,(occurred_at at time zone 'Africa/Cairo')::date
  )
  select d.employee_uid,d.work_date,
    case extract(isodow from d.work_date)::integer
      when 1 then nullif(s.required_minutes_by_weekday->>'monday','null')::integer
      when 2 then nullif(s.required_minutes_by_weekday->>'tuesday','null')::integer
      when 3 then nullif(s.required_minutes_by_weekday->>'wednesday','null')::integer
      when 4 then nullif(s.required_minutes_by_weekday->>'thursday','null')::integer
      when 5 then nullif(s.required_minutes_by_weekday->>'friday','null')::integer
      when 6 then nullif(s.required_minutes_by_weekday->>'saturday','null')::integer
      when 7 then nullif(s.required_minutes_by_weekday->>'sunday','null')::integer
    end,d.worked_seconds
  from daily d
  left join lateral (
    select sv.required_minutes_by_weekday from public.hr_work_schedule_versions sv
    where sv.employee_uid=d.employee_uid and sv.effective_from<=d.work_date
    order by sv.effective_from desc,sv.created_at desc limit 1
  ) s on true
  where (p_from is null or d.work_date>=p_from)
    and (p_through is null or d.work_date<=p_through)
  order by d.work_date desc,d.employee_uid;
end
$hr$;
revoke all on function public.hr_get_attendance_workday_summaries(text,date,date) from public,anon;
grant execute on function public.hr_get_attendance_workday_summaries(text,date,date) to authenticated;

-- Owner-managed leave types. All types are unpaid and have no allowance/balance.
create or replace function public.hr_save_leave_type(
  p_leave_type_id uuid,p_name text,p_description text,p_is_active boolean
) returns jsonb language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.leave.types.manage');
  v_before public.hr_leave_types%rowtype;
  v_row public.hr_leave_types%rowtype;
begin
  if length(trim(coalesce(p_name,'')))=0 then raise exception 'Leave type name is required' using errcode='22023'; end if;
  if p_leave_type_id is null then
    insert into public.hr_leave_types(name,description,is_active,created_by_uid)
    values(trim(p_name),nullif(trim(coalesce(p_description,'')),''),p_is_active,v_actor)
    returning * into v_row;
  else
    select * into v_before from public.hr_leave_types where id=p_leave_type_id for update;
    if not found then raise exception 'Leave type not found' using errcode='P0002'; end if;
    update public.hr_leave_types set name=trim(p_name),
      description=nullif(trim(coalesce(p_description,'')),''),
      is_active=p_is_active,updated_at=clock_timestamp()
    where id=p_leave_type_id returning * into v_row;
  end if;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
  values(v_actor,'hr.leave_type.saved','hr_leave_type',v_row.id::text,
    case when p_leave_type_id is null then null else to_jsonb(v_before) end,to_jsonb(v_row));
  return to_jsonb(v_row);
end
$$;
revoke all on function public.hr_save_leave_type(uuid,text,text,boolean) from public,anon;
grant execute on function public.hr_save_leave_type(uuid,text,text,boolean) to authenticated;

-- One local Cairo calendar-minute axis + employee row lock makes overlap validation
-- safe for mixed full-day/hourly requests even when two submissions race.
create or replace function public.hr_submit_leave_request(
  p_leave_type_id uuid,p_period_kind text,p_start_date date,p_end_date date,
  p_start_minute_of_day integer,p_end_minute_of_day integer,p_reason text
) returns uuid language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_member('hr.leave.request');
  v_type public.hr_leave_types%rowtype;
  v_start bigint;
  v_end bigint;
  v_overlap boolean;
  v_row public.hr_leave_requests%rowtype;
begin
  if p_start_date is null or p_end_date is null or p_end_date<p_start_date
     or length(trim(coalesce(p_reason,'')))=0 then
    raise exception 'Valid leave dates and a mandatory reason are required' using errcode='22023';
  end if;
  if p_period_kind='full_days' then
    if p_start_minute_of_day is not null or p_end_minute_of_day is not null then
      raise exception 'Full-day leave must not include time boundaries' using errcode='22023';
    end if;
    v_start := (p_start_date-date '1970-01-01')::bigint*1440;
    v_end := ((p_end_date-date '1970-01-01')::bigint+1)*1440;
  elsif p_period_kind='hourly' then
    if p_start_date<>p_end_date or p_start_minute_of_day is null or p_end_minute_of_day is null
       or p_start_minute_of_day not between 0 and 1439
       or p_end_minute_of_day not between 1 and 1440
       or p_start_minute_of_day>=p_end_minute_of_day then
      raise exception 'Hourly leave must be a valid same-day interval' using errcode='22023';
    end if;
    v_start := (p_start_date-date '1970-01-01')::bigint*1440+p_start_minute_of_day;
    v_end := (p_start_date-date '1970-01-01')::bigint*1440+p_end_minute_of_day;
  else
    raise exception 'Unknown leave period kind' using errcode='22023';
  end if;

  perform 1 from public.app_users where firebase_uid=v_actor and is_active and role='member' for update;
  if not found or not exists(select 1 from public.hr_employee_profiles where employee_uid=v_actor and archived_at is null) then
    raise exception 'Active enrolled HR employee account required' using errcode='42501';
  end if;
  if not public.has_codex_permission('hr.leave.view') then
    raise exception 'Leave view permission is required to submit leave' using errcode='42501';
  end if;
  select * into v_type from public.hr_leave_types where id=p_leave_type_id and is_active;
  if not found then raise exception 'Active leave type not found' using errcode='P0002'; end if;

  select exists(
    select 1 from public.hr_leave_requests r
    where r.employee_uid=v_actor and r.decision in ('pending','approved')
      and v_start < case when r.period_kind='full_days'
        then ((r.end_date-date '1970-01-01')::bigint+1)*1440
        else (r.start_date-date '1970-01-01')::bigint*1440+r.end_minute_of_day end
      and case when r.period_kind='full_days'
        then (r.start_date-date '1970-01-01')::bigint*1440
        else (r.start_date-date '1970-01-01')::bigint*1440+r.start_minute_of_day end < v_end
  ) into v_overlap;
  if v_overlap then raise exception 'This leave period overlaps a pending or approved request' using errcode='23P01'; end if;

  insert into public.hr_leave_requests(
    employee_uid,leave_type_id,leave_type_name_snapshot,period_kind,
    start_date,end_date,start_minute_of_day,end_minute_of_day,reason
  ) values(v_actor,p_leave_type_id,v_type.name,p_period_kind,p_start_date,p_end_date,
    p_start_minute_of_day,p_end_minute_of_day,trim(p_reason)) returning * into v_row;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,after_data)
  values(v_actor,'hr.leave.requested','hr_leave_request',v_row.id::text,to_jsonb(v_row));
  return v_row.id;
end
$$;
revoke all on function public.hr_submit_leave_request(uuid,text,date,date,integer,integer,text) from public,anon;
grant execute on function public.hr_submit_leave_request(uuid,text,date,date,integer,integer,text) to authenticated;

-- Owner alone decides leave. No employee cancellation RPC is created.
create or replace function public.hr_review_leave_request(p_request_id uuid,p_decision text,p_reason text)
returns void language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_actor text := public.hr_assert_owner('hr.leave.review');
  v_request public.hr_leave_requests%rowtype;
begin
  if p_decision is null or p_decision not in ('approved','rejected')
     or length(trim(coalesce(p_reason,'')))=0 then
    raise exception 'Owner decision and mandatory reason are required' using errcode='22023';
  end if;
  select * into v_request from public.hr_leave_requests where id=p_request_id for update;
  if not found or v_request.decision<>'pending' then raise exception 'Pending leave request not found' using errcode='P0002'; end if;
  update public.hr_leave_requests set decision=p_decision,reviewed_at=clock_timestamp(),
    reviewed_by_uid=v_actor,review_reason=trim(p_reason) where id=p_request_id;
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
  values(v_actor,'hr.leave.'||p_decision,'hr_leave_request',p_request_id::text,to_jsonb(v_request),
    jsonb_build_object('decision',p_decision,'review_reason',trim(p_reason)));
  insert into public.notifications(recipient_uid,title,body,category)
  values(v_request.employee_uid,
    case when p_decision='approved' then 'تمت الموافقة على الإجازة | Leave request approved' else 'تم رفض الإجازة | Leave request rejected' end,
    case when p_decision='approved' then 'تمت الموافقة على طلب الإجازة الخاص بك. | Your leave request was approved.' else 'تم رفض طلب الإجازة الخاص بك. | Your leave request was rejected.' end,
    'hr');
end
$$;
revoke all on function public.hr_review_leave_request(uuid,text,text) from public,anon;
grant execute on function public.hr_review_leave_request(uuid,text,text) to authenticated;

-- Idempotent post-workday deficit dispatch. The pg_cron job calls this trusted RPC
-- after the Cairo date closes. No authenticated client can execute it.
create table if not exists public.hr_workday_deficit_notification_log (
  employee_uid text not null references public.app_users(firebase_uid),
  work_date date not null,
  recipient_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default clock_timestamp(),
  primary key(employee_uid,work_date,recipient_uid)
);
alter table public.hr_workday_deficit_notification_log enable row level security;
revoke all on public.hr_workday_deficit_notification_log from public,anon,authenticated;
grant select,insert on public.hr_workday_deficit_notification_log to service_role;

create or replace function public.hr_emit_workday_deficit_notifications(p_work_date date)
returns integer language plpgsql security definer
set search_path = pg_catalog, public
as $$
declare
  v_summary record;
  v_recipient text;
  v_inserted integer;
  v_total integer := 0;
begin
  if p_work_date is null or p_work_date >= (now() at time zone 'Africa/Cairo')::date then
    raise exception 'Only completed Cairo work dates can be dispatched' using errcode='22023';
  end if;
  for v_summary in
    with effective as (
      select e.id,e.event_order,e.employee_uid,
        coalesce(c.applied_event_type,e.event_type) as event_type,
        coalesce(c.applied_occurred_at,e.occurred_at) as occurred_at
      from public.hr_attendance_events e
      left join lateral (
        select c1.applied_event_type,c1.applied_occurred_at
        from public.hr_attendance_event_corrections c1
        where c1.attendance_event_id=e.id order by c1.applied_at desc limit 1
      ) c on true
    ), ordered as (
      select e.*,
        lead(event_type) over(partition by employee_uid order by occurred_at,event_order) as next_type,
        lead(occurred_at) over(partition by employee_uid order by occurred_at,event_order) as next_at
      from effective e
    ), daily as (
      select employee_uid,(occurred_at at time zone 'Africa/Cairo')::date as work_date,
        floor(sum(extract(epoch from (next_at-occurred_at))))::bigint as worked_seconds
      from ordered where event_type='check_in' and next_type='check_out'
      group by employee_uid,(occurred_at at time zone 'Africa/Cairo')::date
    ), open_workdays as (
      -- An open period is not a zero-duration completed workday. Defer its
      -- deficit decision until a real check-out or approved correction closes it.
      select employee_uid,(occurred_at at time zone 'Africa/Cairo')::date as work_date
      from ordered
      where event_type='check_in' and next_type is distinct from 'check_out'
    )
    select p.employee_uid,p_work_date,
      case extract(isodow from p_work_date)::integer
        when 1 then nullif(s.required_minutes_by_weekday->>'monday','null')::integer
        when 2 then nullif(s.required_minutes_by_weekday->>'tuesday','null')::integer
        when 3 then nullif(s.required_minutes_by_weekday->>'wednesday','null')::integer
        when 4 then nullif(s.required_minutes_by_weekday->>'thursday','null')::integer
        when 5 then nullif(s.required_minutes_by_weekday->>'friday','null')::integer
        when 6 then nullif(s.required_minutes_by_weekday->>'saturday','null')::integer
        when 7 then nullif(s.required_minutes_by_weekday->>'sunday','null')::integer
      end as required_minutes,coalesce(d.worked_seconds,0)::bigint as worked_seconds
    from public.hr_employee_profiles p
    join public.app_users u on u.firebase_uid=p.employee_uid and u.is_active and u.role='member'
    join lateral (
      select sv.required_minutes_by_weekday from public.hr_work_schedule_versions sv
      where sv.employee_uid=p.employee_uid and sv.effective_from<=p_work_date
      order by sv.effective_from desc,sv.created_at desc limit 1
    ) s on true
    left join daily d on d.employee_uid=p.employee_uid and d.work_date=p_work_date
    where p.archived_at is null
      and not exists (
        select 1 from open_workdays ow
        where ow.employee_uid=p.employee_uid and ow.work_date=p_work_date
      )
  loop
    if v_summary.required_minutes is not null
       and v_summary.worked_seconds<v_summary.required_minutes*60 then
      for v_recipient in
        select v_summary.employee_uid
        union select u.firebase_uid from public.app_users u where u.role='owner' and u.is_active
      loop
        insert into public.hr_workday_deficit_notification_log(employee_uid,work_date,recipient_uid)
        values(v_summary.employee_uid,p_work_date,v_recipient) on conflict do nothing;
        get diagnostics v_inserted = row_count;
        if v_inserted=1 then
          insert into public.notifications(recipient_uid,title,body,category)
          values(v_recipient,'تنبيه ساعات العمل | Workday target alert',
            case when v_recipient=v_summary.employee_uid
              then 'الوقت المسجل أقل من ساعات العمل المطلوبة لهذا اليوم. | Your recorded work time was below the required target for this workday.'
              else 'أحد الموظفين سجل وقتًا أقل من الهدف المطلوب. | An employee recorded less time than the required workday target.' end,
            'hr');
          v_total := v_total+1;
        end if;
      end loop;
    end if;
  end loop;
  return v_total;
end
$$;
revoke all on function public.hr_emit_workday_deficit_notifications(date) from public,anon,authenticated;
grant execute on function public.hr_emit_workday_deficit_notifications(date) to service_role;

-- If Supabase pg_cron is already enabled, schedule the daily Cairo workday
-- deficit check after the Cairo date has completed. Do not install extensions here.
-- This scheduler calls the database RPC directly; it does not invoke the Edge Function.
do $hr$
declare v_jobid bigint;
begin
  if to_regclass('cron.job') is not null then
    -- Remove every prior copy, not only the newest one, so reapplying the
    -- migration cannot leave duplicate daily dispatch jobs behind.
    for v_jobid in
      select jobid from cron.job
      where jobname='hr-workday-deficit-notifications'
    loop
      perform cron.unschedule(v_jobid);
    end loop;
    perform cron.schedule(
      'hr-workday-deficit-notifications',
      '5 1 * * *',
      'select public.hr_emit_workday_deficit_notifications(d::date) from generate_series((select min(effective_from) from public.hr_work_schedule_versions), (now() at time zone ''Africa/Cairo'')::date - 1, interval ''1 day'') d;'
    );
  end if;
end
$hr$;


comment on table public.hr_employee_profiles is
  'One-to-one HR enrollment marker for an existing Member login; not a second identity.';
comment on table public.hr_attendance_events is
  'Immutable trusted UTC event stream. Original events are never deleted or rewritten.';
comment on table public.hr_attendance_event_corrections is
  'Append-only approved corrections; original attendance events remain preserved.';
comment on table public.hr_attendance_correction_requests is
  'Member correction requests and management decisions. Members have no SELECT access.';
comment on table public.hr_admin_employee_assignments is
  'Auditable many-to-many Admin-to-Member assignment history. Owner-only mutation.';
comment on table public.hr_work_schedule_versions is
  'Append-only effective-dated weekly required-minute targets. Same-day Cairo updates are allowed.';
comment on table public.hr_leave_requests is
  'Unpaid leave requests with no annual balance, no employee cancellation, and serialized overlap validation.';
comment on table public.hr_leave_types is
  'Owner-managed leave catalogue. No paid flag or employee balance is modeled.';
comment on table public.hr_workday_deficit_notification_log is
  'Idempotency log for post-workday deficit notifications to employee and active Owners.';

commit;
