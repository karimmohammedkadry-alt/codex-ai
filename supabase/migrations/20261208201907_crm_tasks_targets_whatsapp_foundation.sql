-- CODEX CRM/Tasks/WhatsApp foundation migration.
alter table public.clients add column if not exists address text;
update public.clients set phone = '' where phone is null;
alter table public.clients alter column phone set not null;
alter table public.clients drop constraint if exists clients_phone_nonempty;
alter table public.clients add constraint clients_phone_nonempty check (length(trim(phone)) > 0);
create table if not exists public.task_attachments (
 id uuid primary key default gen_random_uuid(), task_id uuid not null references public.tasks(id) on delete cascade,
 uploaded_by_uid text not null references public.app_users(firebase_uid), file_name text not null,
 storage_path text not null unique, mime_type text not null,
 file_size_bytes bigint not null check(file_size_bytes > 0 and file_size_bytes <= 26214400), created_at timestamptz not null default now()
);
alter table public.task_attachments enable row level security;
create policy task_attachments_select on public.task_attachments for select to authenticated using (
 public.is_active_codex_user() and exists(select 1 from public.tasks t where t.id=task_id and public.has_codex_permission('tasks.view')
 and (public.has_codex_permission('tasks.manage_team') or t.assigned_to_uid=public.current_firebase_uid() or t.created_by_uid=public.current_firebase_uid())));
create policy task_attachments_insert on public.task_attachments for insert to authenticated with check (
 public.is_active_codex_user() and uploaded_by_uid=public.current_firebase_uid() and exists(select 1 from public.tasks t where t.id=task_id and public.has_codex_permission('tasks.manage')
 and (public.has_codex_permission('tasks.manage_team') or t.assigned_to_uid=public.current_firebase_uid() or t.created_by_uid=public.current_firebase_uid())));
create policy task_attachments_delete on public.task_attachments for delete to authenticated using (public.has_codex_permission('tasks.manage_team') or uploaded_by_uid=public.current_firebase_uid());
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('codex-task-files','codex-task-files',false,26214400,array['application/pdf','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document']) on conflict(id) do update set public=false,file_size_limit=26214400,allowed_mime_types=excluded.allowed_mime_types;
create policy codex_task_files_read on storage.objects for select to authenticated using(bucket_id='codex-task-files' and public.is_active_codex_user() and exists(select 1 from public.task_attachments a join public.tasks t on t.id=a.task_id where a.storage_path=name and public.has_codex_permission('tasks.view') and (public.has_codex_permission('tasks.manage_team') or t.assigned_to_uid=public.current_firebase_uid() or t.created_by_uid=public.current_firebase_uid())));
create policy codex_task_files_insert on storage.objects for insert to authenticated with check(bucket_id='codex-task-files' and public.is_active_codex_user() and public.has_codex_permission('tasks.manage') and exists(select 1 from public.tasks t where t.id::text=split_part(name,'/',1) and (public.has_codex_permission('tasks.manage_team') or t.assigned_to_uid=public.current_firebase_uid() or t.created_by_uid=public.current_firebase_uid())));
create policy codex_task_files_delete on storage.objects for delete to authenticated using(bucket_id='codex-task-files' and public.has_codex_permission('tasks.manage_team'));
create table if not exists public.employee_targets (
 id uuid primary key default gen_random_uuid(), employee_uid text not null references public.app_users(firebase_uid) on delete cascade,
 metric_key text not null, metric_label text not null, period_type text not null check(period_type in ('weekly','monthly')),
 period_start date not null, period_end date not null, target_value numeric(12,2) not null check(target_value>=0),
 actual_value numeric(12,2) not null default 0 check(actual_value>=0), unit text not null default 'count',
 created_by_uid text not null references public.app_users(firebase_uid), created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(), check(period_end>=period_start)
);
create index if not exists employee_targets_employee_period_idx on public.employee_targets(employee_uid,period_type,period_start desc);
alter table public.employee_targets enable row level security;
create policy employee_targets_select on public.employee_targets for select to authenticated using(public.is_active_codex_user() and (employee_uid=public.current_firebase_uid() or public.has_codex_permission('reports.view_all') or public.has_codex_permission('users.manage')));
create policy employee_targets_manage on public.employee_targets for all to authenticated using(public.is_active_codex_user() and public.has_codex_permission('users.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('users.manage') and created_by_uid=public.current_firebase_uid());
create table if not exists public.whatsapp_templates (
 id uuid primary key default gen_random_uuid(), name text not null, purpose text not null default 'sales', body text not null,
 is_active boolean not null default true, created_by_uid text not null references public.app_users(firebase_uid),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.whatsapp_templates enable row level security;
create policy whatsapp_templates_select on public.whatsapp_templates for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('crm.view'));
create policy whatsapp_templates_manage on public.whatsapp_templates for all to authenticated using(public.is_active_codex_user() and public.has_codex_permission('crm.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('crm.manage') and created_by_uid=public.current_firebase_uid());
create table if not exists public.whatsapp_employee_settings (
 employee_uid text primary key references public.app_users(firebase_uid) on delete cascade,
 phone_e164 text not null check(phone_e164 ~ '^\\+[1-9][0-9]{7,14}$'), is_enabled boolean not null default true,
 updated_by_uid text not null references public.app_users(firebase_uid), updated_at timestamptz not null default now()
);
alter table public.whatsapp_employee_settings enable row level security;
create policy whatsapp_employee_settings_select on public.whatsapp_employee_settings for select to authenticated using(employee_uid=public.current_firebase_uid() or public.has_codex_permission('users.manage'));
create policy whatsapp_employee_settings_manage on public.whatsapp_employee_settings for all to authenticated using(public.has_codex_permission('users.manage')) with check(public.has_codex_permission('users.manage') and updated_by_uid=public.current_firebase_uid());
create table if not exists public.whatsapp_message_logs (
 id uuid primary key default gen_random_uuid(), client_id uuid references public.clients(id) on delete set null,
 template_id uuid references public.whatsapp_templates(id) on delete set null, sent_by_uid text not null references public.app_users(firebase_uid),
 recipient_phone text not null, message_body text not null, provider_message_id text,
 status text not null default 'queued' check(status in ('queued','sent','delivered','read','failed')),
 error_message text, created_at timestamptz not null default now(), sent_at timestamptz
);
alter table public.whatsapp_message_logs enable row level security;
create policy whatsapp_message_logs_select on public.whatsapp_message_logs for select to authenticated using(public.is_active_codex_user() and (sent_by_uid=public.current_firebase_uid() or public.has_codex_permission('reports.view_all')));
create policy whatsapp_message_logs_insert on public.whatsapp_message_logs for insert to authenticated with check(public.is_active_codex_user() and sent_by_uid=public.current_firebase_uid() and public.has_codex_permission('crm.manage'));
create or replace function public.notify_task_assignee() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if new.assigned_to_uid is not null and (tg_op='INSERT' or old.assigned_to_uid is distinct from new.assigned_to_uid) then
  insert into public.notifications(recipient_uid,title,body,category,related_entity_type,related_entity_id)
  values(new.assigned_to_uid,'مهمة جديدة مخصصة لك',new.title,'task','task',new.id);
 end if;
 return new;
end; $$;
revoke all on function public.notify_task_assignee() from public,anon,authenticated;
drop trigger if exists tasks_notify_assignee on public.tasks;
create trigger tasks_notify_assignee after insert or update of assigned_to_uid on public.tasks for each row execute function public.notify_task_assignee();
insert into public.permissions(permission_key,description) values('targets.manage','إدارة الأهداف الأسبوعية والشهرية'),('whatsapp.manage','إدارة قوالب واتساب وإعدادات الإرسال') on conflict(permission_key) do nothing;
insert into public.role_permissions(role_key,permission_key,is_allowed) select r.role_key,p.permission_key,(r.role_key in ('owner','admin')) from public.roles r cross join public.permissions p where p.permission_key in ('targets.manage','whatsapp.manage') on conflict(role_key,permission_key) do nothing;
