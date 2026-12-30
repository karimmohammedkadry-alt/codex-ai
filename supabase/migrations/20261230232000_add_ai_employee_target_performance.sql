-- Expose limited individual employee target metrics to authorized Owners and Managers.
-- No employee IDs, contact details, or target notes are returned.
-- Branch-only: do not apply to Production until approved rollout.

create or replace function public.codex_ai_team_employee_performance(
  p_period_type text default 'monthly',
  p_limit integer default 300
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_rows_total integer := 0;
  v_rows jsonb := '[]'::jsonb;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('reports.view_all') then
    raise exception 'Only authorized Owners and Managers may view individual employee target performance'
      using errcode = '42501';
  end if;

  if nullif(pg_catalog.btrim(coalesce(p_period_type,'')), '') is null
     or pg_catalog.length(p_period_type) > 30
     or p_limit is null or p_limit < 1 or p_limit > 500 then
    raise exception 'Invalid employee performance query limits'
      using errcode = '22023';
  end if;

  select count(*)::integer
    into v_rows_total
    from public.employee_targets t
    join public.app_users u on u.firebase_uid = t.employee_uid
   where t.period_type = p_period_type
     and t.period_start <= current_date
     and t.period_end >= current_date
     and u.is_active = true
     and u.deleted_at is null
     and u.role = 'member';

  select coalesce(
    pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'employee_name', performance.employee_name,
        'department', performance.department,
        'job_title', performance.job_title,
        'metric_key', performance.metric_key,
        'metric_label', performance.metric_label,
        'period_type', performance.period_type,
        'period_start', performance.period_start,
        'period_end', performance.period_end,
        'target_value', performance.target_value,
        'actual_value', performance.actual_value,
        'achievement_percent', performance.achievement_percent,
        'unit', performance.unit
      )
      order by performance.department, performance.employee_name, performance.metric_label
    ),
    '[]'::jsonb
  )
    into v_rows
    from (
      select
        u.full_name as employee_name,
        u.department,
        u.job_title,
        t.metric_key,
        t.metric_label,
        t.period_type,
        t.period_start,
        t.period_end,
        t.target_value,
        t.actual_value,
        case
          when t.target_value > 0 then round((t.actual_value / t.target_value) * 100, 2)
          else null
        end as achievement_percent,
        t.unit
      from public.employee_targets t
      join public.app_users u on u.firebase_uid = t.employee_uid
      where t.period_type = p_period_type
        and t.period_start <= current_date
        and t.period_end >= current_date
        and u.is_active = true
        and u.deleted_at is null
        and u.role = 'member'
      order by u.department, u.full_name, t.metric_label
      limit p_limit
    ) performance;

  return pg_catalog.jsonb_build_object(
    'employee_performance', v_rows,
    'rows_returned', pg_catalog.jsonb_array_length(v_rows),
    'rows_total', v_rows_total,
    'may_be_truncated', v_rows_total > p_limit,
    'privacy', 'Employee names and current-period target metrics only. No employee IDs, contact details, or private target notes are returned.'
  );
end;
$function$;

revoke all on function public.codex_ai_team_employee_performance(text, integer) from public, anon;
grant execute on function public.codex_ai_team_employee_performance(text, integer) to authenticated;
