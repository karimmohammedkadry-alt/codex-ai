-- Owner-only weekly PDF storage, scheduled generation, and retry-safe notifications.
create extension if not exists pg_net with schema extensions;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('owner-weekly-reports','owner-weekly-reports',false,10485760,array['application/pdf'])
on conflict (id) do update
set public=false,file_size_limit=10485760,allowed_mime_types=array['application/pdf'];

drop policy if exists weekly_owner_reports_owner_update on public.weekly_owner_reports;
create policy weekly_owner_reports_owner_update on public.weekly_owner_reports
for update to authenticated
using (exists (
  select 1 from public.app_users u
  where u.firebase_uid=public.current_firebase_uid()
    and u.role='owner' and u.is_active=true
))
with check (exists (
  select 1 from public.app_users u
  where u.firebase_uid=public.current_firebase_uid()
    and u.role='owner' and u.is_active=true
));

drop policy if exists owner_weekly_reports_storage_select on storage.objects;
create policy owner_weekly_reports_storage_select on storage.objects
for select to authenticated using (
  bucket_id='owner-weekly-reports'
  and exists (select 1 from public.app_users u
    where u.firebase_uid=public.current_firebase_uid()
      and u.role='owner' and u.is_active=true)
);
drop policy if exists owner_weekly_reports_storage_insert on storage.objects;
create policy owner_weekly_reports_storage_insert on storage.objects
for insert to authenticated with check (
  bucket_id='owner-weekly-reports'
  and exists (select 1 from public.app_users u
    where u.firebase_uid=public.current_firebase_uid()
      and u.role='owner' and u.is_active=true)
);
drop policy if exists owner_weekly_reports_storage_update on storage.objects;
create policy owner_weekly_reports_storage_update on storage.objects
for update to authenticated
using (bucket_id='owner-weekly-reports' and exists (
  select 1 from public.app_users u
  where u.firebase_uid=public.current_firebase_uid()
    and u.role='owner' and u.is_active=true
))
with check (bucket_id='owner-weekly-reports' and exists (
  select 1 from public.app_users u
  where u.firebase_uid=public.current_firebase_uid()
    and u.role='owner' and u.is_active=true
));

create or replace function codex_private.generate_weekly_owner_report()
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public, codex_private
as $$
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
        'clients_added', (select count(*) from public.clients c
          where c.created_by_user_id = u.firebase_uid
            and c.created_at >= v_start::timestamptz
            and c.created_at < (v_end + 1)::timestamptz),
        'clients_assigned', (select count(*) from public.clients c
          where c.assigned_to_user_id = u.firebase_uid
            and c.created_at >= v_start::timestamptz
            and c.created_at < (v_end + 1)::timestamptz),
        'client_activities', (select count(*) from public.client_activities a
          where a.performed_by_uid = u.firebase_uid
            and a.occurred_at >= v_start::timestamptz
            and a.occurred_at < (v_end + 1)::timestamptz),
        'tasks_assigned', (select count(*) from public.tasks t
          where t.assigned_to_uid = u.firebase_uid
            and t.created_at >= v_start::timestamptz
            and t.created_at < (v_end + 1)::timestamptz),
        'tasks_completed', (select count(*) from public.tasks t
          where t.assigned_to_uid = u.firebase_uid
            and t.status = 'done'
            and t.completed_at >= v_start::timestamptz
            and t.completed_at < (v_end + 1)::timestamptz),
        'tasks_overdue', (select count(*) from public.tasks t
          where t.assigned_to_uid = u.firebase_uid
            and t.status not in ('done','cancelled')
            and t.due_at < (v_end + 1)::timestamptz),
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
    'active_employees', (select count(*) from public.app_users where is_active = true and role <> 'owner'),
    'new_clients', (select count(*) from public.clients where created_at >= v_start::timestamptz and created_at < (v_end + 1)::timestamptz),
    'client_activities', (select count(*) from public.client_activities where occurred_at >= v_start::timestamptz and occurred_at < (v_end + 1)::timestamptz),
    'completed_tasks', (select count(*) from public.tasks where status = 'done' and completed_at >= v_start::timestamptz and completed_at < (v_end + 1)::timestamptz),
    'overdue_open_tasks', (select count(*) from public.tasks where status not in ('done','cancelled') and due_at < (v_end + 1)::timestamptz)
  ) into v_summary;

  v_payload := v_payload || jsonb_build_object('summary', v_summary, 'generated_for', 'owner');
  insert into public.weekly_owner_reports(period_start, period_end, report_payload, pdf_status, generated_at)
  values (v_start, v_end, v_payload, 'pending', now())
  on conflict (period_start, period_end)
  do update set report_payload = excluded.report_payload, pdf_status = 'pending',
    pdf_storage_path = null, generated_at = now()
  returning id into v_report_id;

  insert into public.notifications(recipient_uid, title, body, category, related_entity_type, related_entity_id)
  select u.firebase_uid,
    'تقرير CODEX الأسبوعي جاهز',
    'تم إنشاء ملخص أداء الفريق من ' || v_start::text || ' إلى ' || v_end::text || '. افتح تقارير المالك لمراجعته وتنزيل PDF عند توفره.',
    'weekly_report', 'weekly_owner_report', v_report_id
  from public.app_users u
  where u.is_active = true and u.role = 'owner'
  on conflict (recipient_uid, category, related_entity_id)
  do update set title=excluded.title, body=excluded.body;

  return v_report_id;
end;
$$;

create or replace function codex_private.run_weekly_owner_report()
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, codex_private, net, vault
as $$
declare
  v_project_url text;
  v_cron_secret text;
begin
  perform codex_private.generate_weekly_owner_report();
  select decrypted_secret into v_project_url
  from vault.decrypted_secrets where name='codex_project_url' limit 1;
  select decrypted_secret into v_cron_secret
  from vault.decrypted_secrets where name='codex_weekly_owner_report_cron_secret' limit 1;
  if v_project_url is null or v_cron_secret is null then
    raise exception 'Weekly report Vault secrets are missing';
  end if;
  perform net.http_post(
    url := v_project_url || '/functions/v1/generate-owner-weekly-pdf',
    headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',v_cron_secret),
    body := jsonb_build_object('mode','scheduled'),
    timeout_milliseconds := 300000
  );
end;
$$;

revoke all on function codex_private.generate_weekly_owner_report() from public, anon, authenticated;
revoke all on function codex_private.run_weekly_owner_report() from public, anon, authenticated;
grant execute on function codex_private.generate_weekly_owner_report() to postgres;
grant execute on function codex_private.run_weekly_owner_report() to postgres;

do $$
begin
  if not exists (select 1 from vault.decrypted_secrets where name='codex_project_url') then
    raise exception 'Create Vault secret codex_project_url before scheduling weekly reports';
  end if;
  if not exists (select 1 from vault.decrypted_secrets where name='codex_weekly_owner_report_cron_secret') then
    raise exception 'Create Vault secret codex_weekly_owner_report_cron_secret before scheduling weekly reports';
  end if;
end $$;

select cron.unschedule(jobid) from cron.job where jobname='codex-weekly-owner-report';
select cron.schedule('codex-weekly-owner-report','0 8 * * 4','select codex_private.run_weekly_owner_report();');
