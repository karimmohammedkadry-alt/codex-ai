-- Return limited employee-level workload aggregates to authorized team managers.
-- No employee identifiers, contact details, task titles, or descriptions are exposed.
-- Branch-only: do not apply to Production until approved rollout.

create or replace function public.codex_ai_team_workload_breakdown(
  p_due_within_days integer default 7,
  p_limit integer default 300
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_total_employees integer := 0;
  v_employee_workloads jsonb := '[]'::jsonb;
  v_unassigned jsonb := '{}'::jsonb;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('tasks.view')
     or not private.has_codex_permission('tasks.manage_team') then
    raise exception 'Only authorized team managers may view employee workload'
      using errcode = '42501';
  end if;

  if p_due_within_days is null or p_due_within_days < 1 or p_due_within_days > 90
     or p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception 'Invalid workload breakdown limits'
      using errcode = '22023';
  end if;

  select count(*)::integer
    into v_total_employees
    from public.app_users u
   where u.is_active = true
     and u.deleted_at is null
     and u.role = 'member';

  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'employee_name', employee.full_name,
        'department', employee.department,
        'job_title', employee.job_title,
        'open_tasks', workload.open_tasks,
        'overdue_open_tasks', workload.overdue_open_tasks,
        'due_soon_open_tasks', workload.due_soon_open_tasks,
        'urgent_open_tasks', workload.urgent_open_tasks,
        'estimated_open_minutes', workload.estimated_open_minutes,
        'actual_open_minutes', workload.actual_open_minutes
      )
      order by workload.open_tasks desc, employee.full_name
    ),
    '[]'::jsonb
  )
    into v_employee_workloads
    from (
      select u.firebase_uid, u.full_name, u.department, u.job_title
        from public.app_users u
       where u.is_active = true
         and u.deleted_at is null
         and u.role = 'member'
       order by u.full_name
       limit p_limit
    ) employee
    cross join lateral (
      select
        count(*) filter (
          where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
        )::integer as open_tasks,
        count(*) filter (
          where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
            and t.due_at < pg_catalog.now()
        )::integer as overdue_open_tasks,
        count(*) filter (
          where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
            and t.due_at >= pg_catalog.now()
            and t.due_at <= pg_catalog.now() + pg_catalog.make_interval(days => p_due_within_days)
        )::integer as due_soon_open_tasks,
        count(*) filter (
          where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
            and lower(coalesce(t.priority,'')) = 'urgent'
        )::integer as urgent_open_tasks,
        coalesce(sum(t.estimated_minutes) filter (
          where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
        ),0)::bigint as estimated_open_minutes,
        coalesce(sum(t.actual_minutes) filter (
          where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
        ),0)::bigint as actual_open_minutes
      from public.tasks t
      where t.assigned_to_uid = employee.firebase_uid
    ) workload;

  select pg_catalog.jsonb_build_object(
    'open_tasks', count(*) filter (
      where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
    )::integer,
    'overdue_open_tasks', count(*) filter (
      where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
        and t.due_at < pg_catalog.now()
    )::integer,
    'due_soon_open_tasks', count(*) filter (
      where lower(coalesce(t.status,'')) not in ('done','completed','cancelled')
        and t.due_at >= pg_catalog.now()
        and t.due_at <= pg_catalog.now() + pg_catalog.make_interval(days => p_due_within_days)
    )::integer
  )
    into v_unassigned
    from public.tasks t
   where t.assigned_to_uid is null;

  return pg_catalog.jsonb_build_object(
    'employee_workloads', v_employee_workloads,
    'employees_returned', pg_catalog.jsonb_array_length(v_employee_workloads),
    'employees_total', v_total_employees,
    'may_be_truncated', v_total_employees > p_limit,
    'unassigned_workload', v_unassigned,
    'privacy', 'Employee names, departments, job titles, and task workload counts only. No employee IDs, contact details, task titles, or descriptions are returned.'
  );
end;
$function$;

revoke all on function public.codex_ai_team_workload_breakdown(integer, integer) from public, anon;
grant execute on function public.codex_ai_team_workload_breakdown(integer, integer) to authenticated;
