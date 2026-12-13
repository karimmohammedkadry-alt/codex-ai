CREATE OR REPLACE FUNCTION codex_private.generate_weekly_owner_report()
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'codex_private'
AS $function$
declare
  v_start date := current_date - 7;
  v_end date := current_date - 1;
  v_report_id uuid;
  v_payload jsonb;
  v_summary jsonb;
begin
  select jsonb_build_object(
    'period_start', v_start,
    'period_end', v_end,
    'employees', coalesce((
      select jsonb_agg(jsonb_build_object(
        'employee_uid', u.firebase_uid,
        'employee_name', u.full_name,
        'role', u.role,
        'job_title', u.job_title,
        'department', u.department,
        'clients_added', (
          select count(*) from public.clients c
          where c.created_by_user_id = u.firebase_uid
            and c.created_at >= v_start::timestamptz
            and c.created_at < (v_end + 1)::timestamptz
        ),
        'clients_assigned', (
          select count(*) from public.clients c
          where c.assigned_to_user_id = u.firebase_uid
            and c.created_at >= v_start::timestamptz
            and c.created_at < (v_end + 1)::timestamptz
        ),
        'client_activities', (
          select count(*) from public.client_activities a
          where a.performed_by_uid = u.firebase_uid
            and a.occurred_at >= v_start::timestamptz
            and a.occurred_at < (v_end + 1)::timestamptz
        ),
        'tasks_assigned', (
          select count(*) from public.tasks t
          where t.assigned_to_uid = u.firebase_uid
            and t.created_at >= v_start::timestamptz
            and t.created_at < (v_end + 1)::timestamptz
        ),
        'tasks_completed', (
          select count(*) from public.tasks t
          where t.assigned_to_uid = u.firebase_uid
            and t.status = 'done'
            and t.completed_at >= v_start::timestamptz
            and t.completed_at < (v_end + 1)::timestamptz
        ),
        'tasks_overdue', (
          select count(*) from public.tasks t
          where t.assigned_to_uid = u.firebase_uid
            and t.status not in ('done', 'cancelled')
            and t.due_at < (v_end + 1)::timestamptz
        ),
        'attendance_days_recorded', (
          select count(distinct a.work_date) from public.employee_attendance a
          where a.employee_uid = u.firebase_uid
            and a.work_date between v_start and v_end
        ),
        'attendance_present_days', (
          select count(*) from public.employee_attendance a
          where a.employee_uid = u.firebase_uid
            and a.work_date between v_start and v_end
            and a.status in ('present', 'late')
        ),
        'attendance_late_days', (
          select count(*) from public.employee_attendance a
          where a.employee_uid = u.firebase_uid
            and a.work_date between v_start and v_end
            and a.status = 'late'
        ),
        'attendance_absent_days', (
          select count(*) from public.employee_attendance a
          where a.employee_uid = u.firebase_uid
            and a.work_date between v_start and v_end
            and a.status = 'absent'
        ),
        'attendance_excused_days', (
          select count(*) from public.employee_attendance a
          where a.employee_uid = u.firebase_uid
            and a.work_date between v_start and v_end
            and a.status = 'excused'
        ),
        'weekly_targets', coalesce((
          select jsonb_agg(jsonb_build_object(
            'metric_key', et.metric_key,
            'metric_label', et.metric_label,
            'target_value', et.target_value,
            'actual_value', et.actual_value,
            'unit', et.unit
          ))
          from public.employee_targets et
          where et.employee_uid = u.firebase_uid
            and et.period_type = 'weekly'
            and et.period_start <= v_end
            and et.period_end >= v_start
        ), '[]'::jsonb)
      ) order by u.role, u.full_name)
      from public.app_users u
      where u.is_active = true and u.role <> 'owner'
    ), '[]'::jsonb)
  ) into v_payload;

  select jsonb_build_object(
    'active_employees', (
      select count(*) from public.app_users
      where is_active = true and role <> 'owner'
    ),
    'new_clients', (
      select count(*) from public.clients
      where created_at >= v_start::timestamptz
        and created_at < (v_end + 1)::timestamptz
    ),
    'client_activities', (
      select count(*) from public.client_activities
      where occurred_at >= v_start::timestamptz
        and occurred_at < (v_end + 1)::timestamptz
    ),
    'completed_tasks', (
      select count(*) from public.tasks
      where status = 'done'
        and completed_at >= v_start::timestamptz
        and completed_at < (v_end + 1)::timestamptz
    ),
    'overdue_open_tasks', (
      select count(*) from public.tasks
      where status not in ('done', 'cancelled')
        and due_at < (v_end + 1)::timestamptz
    ),
    'present_employee_days', (
      select count(*) from public.employee_attendance
      where work_date between v_start and v_end
        and status in ('present', 'late')
    ),
    'late_employee_days', (
      select count(*) from public.employee_attendance
      where work_date between v_start and v_end and status = 'late'
    ),
    'recorded_absences', (
      select count(*) from public.employee_attendance
      where work_date between v_start and v_end and status = 'absent'
    ),
    'excused_employee_days', (
      select count(*) from public.employee_attendance
      where work_date between v_start and v_end and status = 'excused'
    )
  ) into v_summary;

  v_payload := v_payload || jsonb_build_object('summary', v_summary, 'generated_for', 'owner');

  insert into public.weekly_owner_reports(period_start, period_end, report_payload, pdf_status, generated_at)
  values (v_start, v_end, v_payload, 'pending', now())
  on conflict (period_start, period_end) do update
    set report_payload = excluded.report_payload,
        pdf_status = 'pending',
        pdf_storage_path = null,
        generated_at = now()
  returning id into v_report_id;

  insert into public.notifications(recipient_uid, title, body, category, related_entity_type, related_entity_id)
  select
    u.firebase_uid,
    'تقرير CODEX الأسبوعي جاهز',
    'تم إنشاء ملخص أداء الفريق والحضور من ' || v_start::text || ' إلى ' || v_end::text || '. افتح تقارير المالك لمراجعته وتنزيل PDF عند توفره.',
    'weekly_report',
    'weekly_owner_report',
    v_report_id
  from public.app_users u
  where u.is_active = true and u.role = 'owner'
  on conflict (recipient_uid, category, related_entity_id)
  do update set title = excluded.title, body = excluded.body;

  return v_report_id;
end
$function$;
