-- Read-only, aggregate sales-rep performance for Owners and Sales Managers.
-- Branch-only: do not apply to Production until rollout approval.

create index if not exists sales_activities_performer_timeline_idx
  on public.sales_activities(performed_by_uid, occurred_at desc);

create or replace function public.codex_ai_sales_team_performance(
  p_period_days integer default 30,
  p_limit integer default 100
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_employee record;
  v_pipeline jsonb;
  v_activity_types jsonb;
  v_total_opportunities integer;
  v_new_opportunities integer;
  v_won_opportunities integer;
  v_lost_opportunities integer;
  v_open_opportunities integer;
  v_activity_count integer;
  v_rows jsonb := '[]'::jsonb;
  v_total_reps integer := 0;
  v_unassigned_open integer := 0;
  v_period_start timestamptz;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('sales.manage') then
    raise exception 'Only authorized Owners and Sales Managers may view sales-rep performance'
      using errcode = '42501';
  end if;

  if p_period_days is null or p_period_days < 7 or p_period_days > 90
     or p_limit is null or p_limit < 1 or p_limit > 100 then
    raise exception 'Invalid sales performance query limits'
      using errcode = '22023';
  end if;

  v_period_start := pg_catalog.now() - pg_catalog.make_interval(days => p_period_days);

  select count(*)::integer
    into v_total_reps
    from public.app_users u
   where u.is_active = true
     and u.deleted_at is null
     and u.role = 'member'
     and pg_catalog.strpos(pg_catalog.lower(coalesce(u.department,'')), 'sales') > 0;

  for v_employee in
    select u.firebase_uid, u.full_name, u.department, u.job_title
      from public.app_users u
     where u.is_active = true
       and u.deleted_at is null
       and u.role = 'member'
       and pg_catalog.strpos(pg_catalog.lower(coalesce(u.department,'')), 'sales') > 0
     order by u.full_name
     limit p_limit
  loop
    select
      count(*)::integer,
      count(*) filter (where o.created_at >= v_period_start)::integer,
      count(*) filter (where lower(o.stage) = 'won')::integer,
      count(*) filter (where lower(o.stage) = 'lost')::integer,
      count(*) filter (where lower(o.stage) not in ('won','lost'))::integer
    into
      v_total_opportunities,
      v_new_opportunities,
      v_won_opportunities,
      v_lost_opportunities,
      v_open_opportunities
    from public.sales_opportunities o
    where o.owner_uid = v_employee.firebase_uid;

    select coalesce(
      pg_catalog.jsonb_object_agg(
        currency,
        pg_catalog.jsonb_build_object(
          'open_opportunities', open_count,
          'pipeline_value', pipeline_value,
          'weighted_value', weighted_value
        )
      ),
      '{}'::jsonb
    )
    into v_pipeline
    from (
      select
        upper(o.currency) as currency,
        count(*) filter (where lower(o.stage) not in ('won','lost'))::integer as open_count,
        coalesce(sum(o.amount) filter (where lower(o.stage) not in ('won','lost')),0) as pipeline_value,
        coalesce(sum(o.amount * o.probability / 100.0) filter (where lower(o.stage) not in ('won','lost')),0) as weighted_value
      from public.sales_opportunities o
      where o.owner_uid = v_employee.firebase_uid
      group by upper(o.currency)
    ) currency_totals;

    select
      count(*)::integer,
      coalesce(pg_catalog.jsonb_object_agg(activity_type, activity_count), '{}'::jsonb)
    into v_activity_count, v_activity_types
    from (
      select a.activity_type, count(*)::integer as activity_count
        from public.sales_activities a
       where a.performed_by_uid = v_employee.firebase_uid
         and a.occurred_at >= v_period_start
       group by a.activity_type
    ) activity_totals;

    v_rows := v_rows || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object(
        'employee_name', v_employee.full_name,
        'department', v_employee.department,
        'job_title', v_employee.job_title,
        'opportunities_total', coalesce(v_total_opportunities,0),
        'new_opportunities_in_period', coalesce(v_new_opportunities,0),
        'won_opportunities_current_snapshot', coalesce(v_won_opportunities,0),
        'lost_opportunities_current_snapshot', coalesce(v_lost_opportunities,0),
        'open_opportunities_current_snapshot', coalesce(v_open_opportunities,0),
        'open_pipeline_by_currency', coalesce(v_pipeline,'{}'::jsonb),
        'sales_activities_in_period', coalesce(v_activity_count,0),
        'activity_types_in_period', coalesce(v_activity_types,'{}'::jsonb)
      )
    );
  end loop;

  select count(*)::integer
    into v_unassigned_open
    from public.sales_opportunities o
   where o.owner_uid is null
     and lower(o.stage) not in ('won','lost');

  return pg_catalog.jsonb_build_object(
    'period_days', p_period_days,
    'period_start', v_period_start,
    'sales_reps_returned', pg_catalog.jsonb_array_length(v_rows),
    'sales_reps_total', v_total_reps,
    'may_be_truncated', v_total_reps > p_limit,
    'sales_reps', v_rows,
    'unassigned_open_opportunities', v_unassigned_open,
    'methodology', 'Opportunity stage and open pipeline are current snapshots. New opportunities and sales activity counts use the selected recent period. Weighted pipeline equals amount multiplied by probability percentage. Currencies are kept separate; no blended employee score is calculated.',
    'privacy', 'Employee names, department, job title, opportunity counts, aggregate pipeline totals, and sales activity counts only. No employee IDs, client names, contact details, or private notes are returned.'
  );
end;
$function$;

revoke all on function public.codex_ai_sales_team_performance(integer, integer) from public, anon;
grant execute on function public.codex_ai_sales_team_performance(integer, integer) to authenticated;

insert into public.codex_ai_agent_tools (
  agent_id, tool_key, permission_key, input_schema,
  approval_required, enabled, risk_level
)
select
  agent.id,
  'sales.team_performance',
  'sales.manage',
  '{
    "type": "object",
    "additionalProperties": false,
    "properties": {
      "period_days": { "type": "integer", "minimum": 7, "maximum": 90 },
      "limit": { "type": "integer", "minimum": 1, "maximum": 100 }
    }
  }'::jsonb,
  false,
  true,
  'low'
from public.codex_ai_agents as agent
where agent.agent_key = 'codex_operations_assistant'
on conflict (agent_id, tool_key) do update
set permission_key = excluded.permission_key,
    input_schema = excluded.input_schema,
    approval_required = excluded.approval_required,
    enabled = excluded.enabled,
    risk_level = excluded.risk_level;
