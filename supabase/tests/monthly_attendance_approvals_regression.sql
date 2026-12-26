-- Read-only regression checks for monthly attendance approvals.
do $$
declare
  v_definition text;
begin
  if to_regclass('public.attendance_period_approvals') is null then
    raise exception 'attendance_period_approvals table is missing';
  end if;

  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'attendance_period_approvals'
       and column_name = 'excused_days'
  ) then
    raise exception 'Attendance excused-day snapshot column is missing';
  end if;

  if not exists (
    select 1 from pg_policies
     where schemaname = 'public'
       and tablename = 'attendance_period_approvals'
       and policyname = 'attendance_period_approvals_read'
       and cmd = 'SELECT'
  ) then
    raise exception 'Attendance approval read policy is missing';
  end if;

  if has_table_privilege('authenticated', 'public.attendance_period_approvals', 'INSERT')
     or has_table_privilege('authenticated', 'public.attendance_period_approvals', 'UPDATE')
     or has_table_privilege('authenticated', 'public.attendance_period_approvals', 'DELETE') then
    raise exception 'Authenticated users must not mutate attendance approvals directly';
  end if;

  if not has_function_privilege('authenticated',
       'public.submit_attendance_period(text,date,date)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.review_attendance_period(uuid,text,text)', 'EXECUTE') then
    raise exception 'Authenticated attendance workflow RPC grants are missing';
  end if;

  select pg_get_functiondef('public.submit_attendance_period(text,date,date)'::regprocedure)
    into v_definition;
  if position('attendance.manage' in v_definition) = 0
     or position('on conflict' in lower(v_definition)) = 0 then
    raise exception 'Attendance submission permission or idempotent upsert is missing';
  end if;

  select pg_get_functiondef('public.review_attendance_period(uuid,text,text)'::regprocedure)
    into v_definition;
  if position('attendance.review' in v_definition) = 0
     or position('status = ''pending''' in v_definition) = 0
     or position('submitted_by_uid <> v_actor_uid' in v_definition) = 0 then
    raise exception 'Attendance review permission or pending-state guard is missing';
  end if;

  if not exists (
    select 1 from public.role_permissions
     where role_key in ('owner', 'admin')
       and permission_key = 'attendance.review'
       and is_allowed = true
  ) then
    raise exception 'Owner/admin attendance review permission is missing';
  end if;
end;
$$;
