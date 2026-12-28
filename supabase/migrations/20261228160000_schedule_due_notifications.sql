-- Deliver task and CRM follow-up reminders even when a user does not open
-- the notification center. This migration depends on notifications.is_active.
create or replace function private.sync_codex_due_notifications()
returns integer
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_synced integer := 0;
begin
  -- Retire reminders that are no longer due, were completed, or changed owner.
  with desired as (
    select
      coalesce(t.assigned_to_uid, t.created_by_uid) as recipient_uid,
      case when t.due_at < pg_catalog.now() then 'task_overdue' else 'task_due_soon' end as category,
      'مهمة متأخرة'::text as overdue_title,
      'موعد التسليم فات بالفعل: ' || t.title as overdue_body,
      'موعد تسليم قريب'::text as due_title,
      'موعد المهمة خلال 24 ساعة: ' || t.title as due_body,
      'task'::text as related_entity_type,
      t.id as related_entity_id,
      t.due_at
    from public.tasks t
    join public.app_users u
      on u.firebase_uid = coalesce(t.assigned_to_uid, t.created_by_uid)
     and u.is_active is true
     and u.deleted_at is null
    where t.status not in ('done', 'cancelled')
      and t.due_at is not null
      and t.due_at <= pg_catalog.now() + interval '24 hours'

    union all

    select
      a.performed_by_uid,
      case when a.follow_up_at < pg_catalog.now()
        then 'crm_follow_up_overdue' else 'crm_follow_up_due' end,
      'متابعة عميل متأخرة',
      'موعد المتابعة فات: ' || a.title,
      'موعد متابعة عميل قريب',
      'موعد المتابعة خلال 24 ساعة: ' || a.title,
      'client_activity',
      a.id,
      a.follow_up_at
    from public.client_activities a
    join public.app_users u
      on u.firebase_uid = a.performed_by_uid
     and u.is_active is true
     and u.deleted_at is null
    where a.follow_up_status = 'pending'
      and a.follow_up_at is not null
      and a.follow_up_at <= pg_catalog.now() + interval '24 hours'

    union all

    select
      a.performed_by_uid,
      case when a.follow_up_at < pg_catalog.now()
        then 'crm_follow_up_overdue' else 'crm_follow_up_due' end,
      'متابعة فرصة بيع متأخرة',
      'موعد متابعة فرصة البيع فات: ' || a.title,
      'موعد متابعة فرصة بيع قريب',
      'موعد متابعة فرصة البيع خلال 24 ساعة: ' || a.title,
      'sales_activity',
      a.id,
      a.follow_up_at
    from public.sales_activities a
    join public.app_users u
      on u.firebase_uid = a.performed_by_uid
     and u.is_active is true
     and u.deleted_at is null
    where a.follow_up_status = 'pending'
      and a.follow_up_at is not null
      and a.follow_up_at <= pg_catalog.now() + interval '24 hours'
  )
  update public.notifications n
     set is_active = false
   where n.is_active is true
     and n.category in (
       'task_due_soon', 'task_overdue',
       'crm_follow_up_due', 'crm_follow_up_overdue'
     )
     and not exists (
       select 1
         from desired d
        where d.recipient_uid = n.recipient_uid
          and d.category = n.category
          and d.related_entity_id = n.related_entity_id
     );

  with desired as (
    select
      coalesce(t.assigned_to_uid, t.created_by_uid) as recipient_uid,
      case when t.due_at < pg_catalog.now() then 'task_overdue' else 'task_due_soon' end as category,
      case when t.due_at < pg_catalog.now() then 'مهمة متأخرة' else 'موعد تسليم قريب' end as title,
      case when t.due_at < pg_catalog.now()
        then 'موعد التسليم فات بالفعل: ' || t.title
        else 'موعد المهمة خلال 24 ساعة: ' || t.title end as body,
      'task'::text as related_entity_type,
      t.id as related_entity_id
    from public.tasks t
    join public.app_users u
      on u.firebase_uid = coalesce(t.assigned_to_uid, t.created_by_uid)
     and u.is_active is true
     and u.deleted_at is null
    where t.status not in ('done', 'cancelled')
      and t.due_at is not null
      and t.due_at <= pg_catalog.now() + interval '24 hours'

    union all

    select
      a.performed_by_uid,
      case when a.follow_up_at < pg_catalog.now()
        then 'crm_follow_up_overdue' else 'crm_follow_up_due' end,
      case when a.follow_up_at < pg_catalog.now()
        then 'متابعة عميل متأخرة' else 'موعد متابعة عميل قريب' end,
      case when a.follow_up_at < pg_catalog.now()
        then 'موعد المتابعة فات: ' || a.title
        else 'موعد المتابعة خلال 24 ساعة: ' || a.title end,
      'client_activity',
      a.id
    from public.client_activities a
    join public.app_users u
      on u.firebase_uid = a.performed_by_uid
     and u.is_active is true
     and u.deleted_at is null
    where a.follow_up_status = 'pending'
      and a.follow_up_at is not null
      and a.follow_up_at <= pg_catalog.now() + interval '24 hours'

    union all

    select
      a.performed_by_uid,
      case when a.follow_up_at < pg_catalog.now()
        then 'crm_follow_up_overdue' else 'crm_follow_up_due' end,
      case when a.follow_up_at < pg_catalog.now()
        then 'متابعة فرصة بيع متأخرة' else 'موعد متابعة فرصة بيع قريب' end,
      case when a.follow_up_at < pg_catalog.now()
        then 'موعد متابعة فرصة البيع فات: ' || a.title
        else 'موعد متابعة فرصة البيع خلال 24 ساعة: ' || a.title end,
      'sales_activity',
      a.id
    from public.sales_activities a
    join public.app_users u
      on u.firebase_uid = a.performed_by_uid
     and u.is_active is true
     and u.deleted_at is null
    where a.follow_up_status = 'pending'
      and a.follow_up_at is not null
      and a.follow_up_at <= pg_catalog.now() + interval '24 hours'
  )
  insert into public.notifications as existing_notice (
    recipient_uid, title, body, category,
    related_entity_type, related_entity_id, is_active
  )
  select recipient_uid, title, body, category,
         related_entity_type, related_entity_id, true
    from desired
  on conflict (recipient_uid, category, related_entity_id)
  do update set
    title = excluded.title,
    body = excluded.body,
    related_entity_type = excluded.related_entity_type,
    read_at = case
      when existing_notice.is_active is false then null
      else existing_notice.read_at
    end,
    created_at = case
      when existing_notice.is_active is false then pg_catalog.now()
      else existing_notice.created_at
    end,
    is_active = true;

  get diagnostics v_synced = row_count;
  return v_synced;
end;
$function$;

revoke all on function private.sync_codex_due_notifications()
  from public, anon, authenticated;
grant execute on function private.sync_codex_due_notifications()
  to service_role;

do $schedule$
declare
  v_job_id bigint;
begin
  select jobid into v_job_id
    from cron.job
   where jobname = 'codex-due-notification-sync'
   limit 1;
  if v_job_id is not null then
    perform cron.unschedule(v_job_id);
  end if;
  perform cron.schedule(
    'codex-due-notification-sync',
    '*/15 * * * *',
    'select private.sync_codex_due_notifications();'
  );
end;
$schedule$;
