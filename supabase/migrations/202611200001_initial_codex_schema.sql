-- CODEX System 2.0 — single-company internal operations + CRM
-- Supabase Auth is the only identity provider. The final auth migration binds auth.uid() to app_users.
create extension if not exists pgcrypto;

create table if not exists public.app_users (
  firebase_uid text primary key,
  full_name text not null,
  email text,
  role text not null default 'member' check (role in ('owner','admin','member')),
  is_active boolean not null default true,
  job_title text,
  department text,
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.roles (
  role_key text primary key check (role_key in ('owner','admin','member')),
  display_name text not null,
  description text not null default ''
);
insert into public.roles(role_key,display_name,description) values
 ('owner','Owner','المالك — تحكم كامل في النظام والمستخدمين والصلاحيات'),
 ('admin','Admin','مدير — إدارة التشغيل والفريق'),
 ('member','Member','عضو — الوصول وفق الصلاحيات الممنوحة')
on conflict (role_key) do nothing;

create table if not exists public.permissions (
  permission_key text primary key,
  description text not null
);
insert into public.permissions(permission_key,description) values
 ('users.manage','إدارة المستخدمين والأدوار'),
 ('clients.import','استيراد ملفات العملاء'),
 ('clients.assign','توزيع العملاء على الموظفين'),
 ('clients.view_all','عرض جميع العملاء'),
 ('clients.export_all','تصدير جميع العملاء'),
 ('clients.update_assigned','تعديل بيانات العملاء المخصصين'),
 ('tasks.manage_team','إدارة مهام الفريق'),
 ('projects.manage','إدارة المشروعات'),
 ('reports.view_all','عرض تقارير الإدارة'),
 ('settings.manage','إدارة إعدادات النظام')
on conflict (permission_key) do nothing;

create table if not exists public.user_permission_overrides (
  id uuid primary key default gen_random_uuid(),
  firebase_uid text not null references public.app_users(firebase_uid) on delete cascade,
  permission_key text not null references public.permissions(permission_key) on delete cascade,
  is_allowed boolean not null,
  granted_by text references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  unique(firebase_uid, permission_key)
);

create table if not exists public.client_import_batches (
  id uuid primary key default gen_random_uuid(),
  file_name text not null,
  storage_path text not null,
  uploaded_by text not null references public.app_users(firebase_uid),
  status text not null default 'uploaded' check (status in ('uploaded','processing','completed','failed','cancelled')),
  total_rows integer not null default 0 check (total_rows >= 0),
  imported_rows integer not null default 0 check (imported_rows >= 0),
  skipped_rows integer not null default 0 check (skipped_rows >= 0),
  error_rows integer not null default 0 check (error_rows >= 0),
  summary jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

create table if not exists public.clients (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (length(trim(full_name)) > 0),
  company_name text,
  phone text,
  email text,
  source text,
  status text not null default 'new' check (status in ('new','contacted','interested','not_interested','qualified','converted','inactive')),
  notes text,
  custom_fields jsonb not null default '{}'::jsonb,
  assigned_to_user_id text references public.app_users(firebase_uid),
  created_by_user_id text not null references public.app_users(firebase_uid),
  import_batch_id uuid references public.client_import_batches(id),
  last_contacted_at timestamptz,
  next_follow_up_at timestamptz,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_clients_assigned_updated on public.clients(assigned_to_user_id, updated_at desc) where not is_archived;
create index if not exists idx_clients_phone on public.clients(phone) where phone is not null;
create index if not exists idx_clients_email on public.clients(lower(email)) where email is not null;
create index if not exists idx_clients_import_batch on public.clients(import_batch_id);

create table if not exists public.client_assignments (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.clients(id) on delete cascade,
  employee_uid text not null references public.app_users(firebase_uid),
  assigned_by_uid text not null references public.app_users(firebase_uid),
  assigned_at timestamptz not null default now(),
  unassigned_at timestamptz,
  assignment_note text
);
create unique index if not exists uq_client_current_assignment on public.client_assignments(client_id) where unassigned_at is null;
create index if not exists idx_client_assignments_employee on public.client_assignments(employee_uid, assigned_at desc);

create table if not exists public.client_activities (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.clients(id) on delete cascade,
  performed_by_uid text not null references public.app_users(firebase_uid),
  activity_type text not null check (activity_type in ('call','whatsapp','email','meeting','note','follow_up','status_change')),
  title text not null,
  description text,
  outcome text,
  follow_up_status text not null default 'pending' check (follow_up_status in ('pending','completed','cancelled')),
  priority text not null default 'medium' check (priority in ('low','medium','high')),
  occurred_at timestamptz not null default now(),
  follow_up_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists idx_client_activities_client_time on public.client_activities(client_id, occurred_at desc);
create index if not exists idx_client_activities_user_time on public.client_activities(performed_by_uid, occurred_at desc);

create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  description text,
  status text not null default 'planned' check (status in ('planned','active','on_hold','completed','cancelled')),
  priority text not null default 'medium' check (priority in ('low','medium','high','urgent')),
  start_date date,
  due_date date,
  owner_uid text not null references public.app_users(firebase_uid),
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (due_date is null or start_date is null or due_date >= start_date)
);
create table if not exists public.project_members (
  project_id uuid not null references public.projects(id) on delete cascade,
  employee_uid text not null references public.app_users(firebase_uid),
  added_by_uid text not null references public.app_users(firebase_uid),
  added_at timestamptz not null default now(),
  primary key(project_id, employee_uid)
);

create table if not exists public.tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(trim(title)) > 0),
  description text,
  status text not null default 'todo' check (status in ('todo','in_progress','blocked','done','cancelled')),
  priority text not null default 'medium' check (priority in ('low','medium','high','urgent')),
  assigned_to_uid text references public.app_users(firebase_uid),
  created_by_uid text not null references public.app_users(firebase_uid),
  project_id uuid references public.projects(id) on delete set null,
  client_id uuid references public.clients(id) on delete set null,
  due_at timestamptz,
  completed_at timestamptz,
  estimated_minutes integer check (estimated_minutes is null or estimated_minutes >= 0),
  actual_minutes integer check (actual_minutes is null or actual_minutes >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_tasks_assignee_status_due on public.tasks(assigned_to_uid,status,due_at);
create index if not exists idx_tasks_project on public.tasks(project_id);

create table if not exists public.internal_messages (
  id uuid primary key default gen_random_uuid(),
  sender_uid text not null references public.app_users(firebase_uid),
  recipient_uid text references public.app_users(firebase_uid),
  team_wide boolean not null default false,
  subject text,
  body text not null check (length(trim(body)) > 0),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  check (recipient_uid is not null or team_wide)
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_uid text not null references public.app_users(firebase_uid),
  title text not null,
  body text not null default '',
  category text not null default 'general',
  related_entity_type text,
  related_entity_id uuid,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists idx_notifications_recipient on public.notifications(recipient_uid,created_at desc);

create table if not exists public.kpi_definitions (
  id uuid primary key default gen_random_uuid(),
  key text not null unique,
  name text not null,
  description text,
  unit text not null default 'count',
  target_value numeric,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.kpi_entries (
  id uuid primary key default gen_random_uuid(),
  kpi_id uuid not null references public.kpi_definitions(id) on delete cascade,
  employee_uid text not null references public.app_users(firebase_uid),
  period_start date not null,
  period_end date not null,
  actual_value numeric not null default 0,
  entered_by_uid text not null references public.app_users(firebase_uid),
  notes text,
  created_at timestamptz not null default now(),
  check(period_end >= period_start),
  unique(kpi_id,employee_uid,period_start,period_end)
);

create table if not exists public.data_export_logs (
  id uuid primary key default gen_random_uuid(),
  exported_by_uid text not null references public.app_users(firebase_uid),
  export_type text not null check (export_type in ('assigned_clients','all_clients','client_import_errors','report')),
  row_count integer not null default 0 check (row_count >= 0),
  filters jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  actor_uid text,
  action text not null,
  entity_type text not null,
  entity_id text,
  before_data jsonb,
  after_data jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_audit_logs_entity on public.audit_logs(entity_type,entity_id,created_at desc);

create table if not exists public.user_preferences (
  firebase_uid text primary key references public.app_users(firebase_uid) on delete cascade,
  locale text not null default 'ar' check (locale in ('ar','en')),
  theme_mode text not null default 'light' check (theme_mode in ('light','dark','system')),
  notifications_enabled boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.app_settings (
  setting_key text primary key,
  setting_value jsonb not null,
  updated_by_uid text references public.app_users(firebase_uid),
  updated_at timestamptz not null default now()
);

-- The legacy UID reference is text. Supabase Auth UUIDs are stored as text to preserve foreign keys.
create or replace function public.current_firebase_uid() returns text
language sql stable as $$ select auth.jwt() ->> 'sub' $$;
create or replace function public.current_codex_role() returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select u.role from public.app_users u where u.firebase_uid = public.current_firebase_uid() and u.is_active), 'employee')
$$;
create or replace function public.is_codex_admin_or_manager() returns boolean
language sql stable security definer set search_path = public as $$
  select public.current_codex_role() in ('admin','manager')
$$;
create or replace function public.can_manage_codex_users() returns boolean
language sql stable security definer set search_path = public as $$
  select public.current_codex_role() = 'admin'
$$;
create or replace function public.is_assigned_client(p_client_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.clients c where c.id = p_client_id and c.assigned_to_user_id = public.current_firebase_uid() and not c.is_archived)
$$;

-- Prevent employees from changing assignment ownership or creator metadata.
create or replace function public.guard_client_assignment_fields() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.assigned_to_user_id is distinct from old.assigned_to_user_id
     and coalesce(current_setting('codex.assignment_rpc', true), '') <> 'on' then
    raise exception 'Client reassignment must use assign_clients_bulk';
  end if;
  if new.created_by_user_id is distinct from old.created_by_user_id and public.current_codex_role() <> 'admin' then
    raise exception 'Only an admin may correct client creator metadata';
  end if;
  if public.current_codex_role() = 'employee' and new.is_archived is distinct from old.is_archived then
    raise exception 'Employees cannot archive clients';
  end if;
  new.updated_at = now();
  return new;
end $$;
drop trigger if exists trg_guard_client_assignment_fields on public.clients;
create trigger trg_guard_client_assignment_fields before update on public.clients for each row execute function public.guard_client_assignment_fields();

create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$ begin new.updated_at = now(); return new; end $$;
drop trigger if exists trg_users_touch on public.app_users;
create trigger trg_users_touch before update on public.app_users for each row execute function public.touch_updated_at();
drop trigger if exists trg_projects_touch on public.projects;
create trigger trg_projects_touch before update on public.projects for each row execute function public.touch_updated_at();
drop trigger if exists trg_tasks_touch on public.tasks;
create trigger trg_tasks_touch before update on public.tasks for each row execute function public.touch_updated_at();

create or replace function public.write_audit_log() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  entity_id_value text;
begin
  entity_id_value := coalesce(to_jsonb(new)->>'id', to_jsonb(old)->>'id');
  insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
  values(public.current_firebase_uid(), lower(tg_op), tg_table_name, entity_id_value,
    case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) else null end,
    case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) else null end);
  if tg_op = 'DELETE' then return old; else return new; end if;
end $$;
drop trigger if exists trg_clients_audit on public.clients;
create trigger trg_clients_audit after insert or update or delete on public.clients for each row execute function public.write_audit_log();
drop trigger if exists trg_tasks_audit on public.tasks;
create trigger trg_tasks_audit after insert or update or delete on public.tasks for each row execute function public.write_audit_log();
drop trigger if exists trg_projects_audit on public.projects;
create trigger trg_projects_audit after insert or update or delete on public.projects for each row execute function public.write_audit_log();
drop trigger if exists trg_client_assignments_audit on public.client_assignments;
create trigger trg_client_assignments_audit after insert or update or delete on public.client_assignments for each row execute function public.write_audit_log();
drop trigger if exists trg_client_activities_audit on public.client_activities;
create trigger trg_client_activities_audit after insert or update or delete on public.client_activities for each row execute function public.write_audit_log();

-- RLS: default deny. Client records are visible to admin/manager or the assigned employee only.
alter table public.app_users enable row level security;
alter table public.user_permission_overrides enable row level security;
alter table public.client_import_batches enable row level security;
alter table public.clients enable row level security;
alter table public.client_assignments enable row level security;
alter table public.client_activities enable row level security;
alter table public.projects enable row level security;
alter table public.project_members enable row level security;
alter table public.tasks enable row level security;
alter table public.internal_messages enable row level security;
alter table public.notifications enable row level security;
alter table public.kpi_definitions enable row level security;
alter table public.kpi_entries enable row level security;
alter table public.data_export_logs enable row level security;
alter table public.audit_logs enable row level security;
alter table public.app_settings enable row level security;
alter table public.user_preferences enable row level security;
alter table public.roles enable row level security;
alter table public.permissions enable row level security;

create policy users_select_self_or_management on public.app_users for select to authenticated using (firebase_uid = public.current_firebase_uid() or public.current_codex_role() in ('admin','manager'));
create policy users_admin_all on public.app_users for all to authenticated using (public.current_codex_role() = 'admin') with check (public.current_codex_role() = 'admin');
create policy roles_authenticated_read on public.roles for select to authenticated using (true);
create policy permissions_authenticated_read on public.permissions for select to authenticated using (true);
create policy overrides_admin_all on public.user_permission_overrides for all to authenticated using (public.current_codex_role() = 'admin') with check (public.current_codex_role() = 'admin');

create policy clients_select_scoped on public.clients for select to authenticated using (
  public.current_codex_role() in ('admin','manager') or (not is_archived and assigned_to_user_id = public.current_firebase_uid())
);
create policy clients_insert_admin_manager on public.clients for insert to authenticated with check (
  public.current_codex_role() in ('admin','manager') and created_by_user_id = public.current_firebase_uid()
);
create policy clients_update_scoped on public.clients for update to authenticated using (
  public.current_codex_role() in ('admin','manager') or (not is_archived and assigned_to_user_id = public.current_firebase_uid())
) with check (
  public.current_codex_role() in ('admin','manager') or (not is_archived and assigned_to_user_id = public.current_firebase_uid())
);
create policy clients_delete_admin_only on public.clients for delete to authenticated using (public.current_codex_role() = 'admin');

create policy import_batches_read_management on public.client_import_batches for select to authenticated using (public.current_codex_role() in ('admin','manager'));
create policy import_batches_insert_management on public.client_import_batches for insert to authenticated with check (public.current_codex_role() in ('admin','manager') and uploaded_by = public.current_firebase_uid());
create policy import_batches_update_management on public.client_import_batches for update to authenticated using (public.current_codex_role() in ('admin','manager')) with check (public.current_codex_role() in ('admin','manager'));
create policy assignments_select_scoped on public.client_assignments for select to authenticated using (public.current_codex_role() in ('admin','manager') or employee_uid = public.current_firebase_uid());
create policy assignments_insert_management on public.client_assignments for insert to authenticated with check (public.current_codex_role() in ('admin','manager') and assigned_by_uid = public.current_firebase_uid());
create policy assignments_update_management on public.client_assignments for update to authenticated using (public.current_codex_role() in ('admin','manager')) with check (public.current_codex_role() in ('admin','manager'));
create policy client_activities_select_scoped on public.client_activities for select to authenticated using (public.current_codex_role() in ('admin','manager') or public.is_assigned_client(client_id));
create policy client_activities_insert_scoped on public.client_activities for insert to authenticated with check (performed_by_uid = public.current_firebase_uid() and (public.current_codex_role() in ('admin','manager') or public.is_assigned_client(client_id)));
create policy client_activities_update_scoped on public.client_activities for update to authenticated using (public.current_codex_role() in ('admin','manager') or (performed_by_uid = public.current_firebase_uid() and public.is_assigned_client(client_id))) with check (public.current_codex_role() in ('admin','manager') or (performed_by_uid = public.current_firebase_uid() and public.is_assigned_client(client_id)));
create policy client_activities_delete_admin_manager on public.client_activities for delete to authenticated using (public.current_codex_role() in ('admin','manager'));

create policy projects_select_team on public.projects for select to authenticated using (public.current_codex_role() in ('admin','manager') or owner_uid = public.current_firebase_uid() or exists(select 1 from public.project_members pm where pm.project_id = id and pm.employee_uid = public.current_firebase_uid()));
create policy projects_manage_admin_manager on public.projects for all to authenticated using (public.current_codex_role() in ('admin','manager')) with check (public.current_codex_role() in ('admin','manager'));
create policy project_members_select_team on public.project_members for select to authenticated using (public.current_codex_role() in ('admin','manager') or employee_uid = public.current_firebase_uid());
create policy project_members_manage_admin_manager on public.project_members for all to authenticated using (public.current_codex_role() in ('admin','manager')) with check (public.current_codex_role() in ('admin','manager'));

create policy tasks_select_scoped on public.tasks for select to authenticated using (public.current_codex_role() in ('admin','manager') or assigned_to_uid = public.current_firebase_uid() or created_by_uid = public.current_firebase_uid());
create policy tasks_insert_manager_or_self on public.tasks for insert to authenticated with check (public.current_codex_role() in ('admin','manager') or (created_by_uid = public.current_firebase_uid() and assigned_to_uid = public.current_firebase_uid()));
create policy tasks_update_scoped on public.tasks for update to authenticated using (public.current_codex_role() in ('admin','manager') or assigned_to_uid = public.current_firebase_uid()) with check (public.current_codex_role() in ('admin','manager') or assigned_to_uid = public.current_firebase_uid());
create policy tasks_delete_admin_manager on public.tasks for delete to authenticated using (public.current_codex_role() in ('admin','manager'));

create policy messages_select_participants on public.internal_messages for select to authenticated using (sender_uid = public.current_firebase_uid() or recipient_uid = public.current_firebase_uid() or team_wide);
create policy messages_insert_self on public.internal_messages for insert to authenticated with check (sender_uid = public.current_firebase_uid());
create policy messages_update_recipient on public.internal_messages for update to authenticated using (recipient_uid = public.current_firebase_uid()) with check (recipient_uid = public.current_firebase_uid());
revoke update on public.internal_messages from anon, authenticated;
grant update(read_at) on public.internal_messages to authenticated;
create policy notifications_self on public.notifications for all to authenticated using (recipient_uid = public.current_firebase_uid()) with check (recipient_uid = public.current_firebase_uid());
create policy kpi_definitions_read on public.kpi_definitions for select to authenticated using (true);
create policy kpi_definitions_admin_manager on public.kpi_definitions for all to authenticated using (public.current_codex_role() in ('admin','manager')) with check (public.current_codex_role() in ('admin','manager'));
create policy kpi_entries_select_scoped on public.kpi_entries for select to authenticated using (public.current_codex_role() in ('admin','manager') or employee_uid = public.current_firebase_uid());
create policy kpi_entries_manage_admin_manager on public.kpi_entries for all to authenticated using (public.current_codex_role() in ('admin','manager')) with check (public.current_codex_role() in ('admin','manager'));
create policy export_logs_select_admin_manager on public.data_export_logs for select to authenticated using (public.current_codex_role() in ('admin','manager') or exported_by_uid = public.current_firebase_uid());
create policy export_logs_insert_self on public.data_export_logs for insert to authenticated with check (exported_by_uid = public.current_firebase_uid());
create policy audit_logs_select_admin_manager on public.audit_logs for select to authenticated using (public.current_codex_role() in ('admin','manager'));
create policy preferences_self on public.user_preferences for all to authenticated using (firebase_uid = public.current_firebase_uid()) with check (firebase_uid = public.current_firebase_uid());
create policy settings_read_auth on public.app_settings for select to authenticated using (true);
create policy settings_write_admin on public.app_settings for all to authenticated using (public.current_codex_role() = 'admin') with check (public.current_codex_role() = 'admin');

-- RLS controls row access; authenticated clients need table privileges to reach their policies.
revoke all on all tables in schema public from anon;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;

-- Do not grant client-side access to internal audit rows for writes or deletes.
revoke all on public.audit_logs from anon, authenticated;
grant select on public.audit_logs to authenticated;
revoke all on public.data_export_logs from anon, authenticated;
grant select, insert on public.data_export_logs to authenticated;

-- Private bucket. Uploads/imports must be scoped to the authenticated uploader; no public bucket access.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('codex-private','codex-private',false,20971520,
 array['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','application/vnd.ms-excel','text/csv','application/pdf','image/jpeg','image/png'])
on conflict (id) do update set public = false, file_size_limit = 20971520;
create policy codex_storage_read_scoped on storage.objects for select to authenticated using (
 bucket_id = 'codex-private' and (public.current_codex_role() in ('admin','manager') or (storage.foldername(name))[1] = public.current_firebase_uid())
);
create policy codex_storage_upload_scoped on storage.objects for insert to authenticated with check (
 bucket_id = 'codex-private' and (public.current_codex_role() in ('admin','manager') or (storage.foldername(name))[1] = public.current_firebase_uid())
);
create policy codex_storage_delete_admin on storage.objects for delete to authenticated using (bucket_id = 'codex-private' and public.current_codex_role() = 'admin');

-- IMPORTANT: provision the first admin using a trusted SQL editor / server-side process only.
-- insert into public.app_users(firebase_uid,full_name,email,role) values ('FIREBASE_UID','CODEX Admin','admin@example.com','admin');

-- Staging rows make imports reviewable and support row-level error reporting before commit.
create table if not exists public.client_import_rows (
  id uuid primary key default gen_random_uuid(),
  batch_id uuid not null references public.client_import_batches(id) on delete cascade,
  row_number integer not null check (row_number > 0),
  raw_data jsonb not null,
  normalized_data jsonb,
  validation_errors jsonb not null default '[]'::jsonb,
  row_status text not null default 'pending' check (row_status in ('pending','valid','duplicate','invalid','imported','skipped')),
  client_id uuid references public.clients(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(batch_id,row_number)
);
alter table public.client_import_rows enable row level security;
create policy import_rows_read_management on public.client_import_rows for select to authenticated using (public.current_codex_role() in ('admin','manager'));
create policy import_rows_insert_management on public.client_import_rows for insert to authenticated with check (public.current_codex_role() in ('admin','manager'));
create policy import_rows_update_management on public.client_import_rows for update to authenticated using (public.current_codex_role() in ('admin','manager')) with check (public.current_codex_role() in ('admin','manager'));
revoke all on public.client_import_rows from anon;
grant select, insert, update on public.client_import_rows to authenticated;

-- Atomic assignment: preserve history and update the current owner in one database transaction.
create or replace function public.assign_clients_bulk(p_client_ids uuid[], p_employee_uid text, p_note text default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  affected integer;
begin
  if public.current_codex_role() not in ('admin','manager') then
    raise exception 'Not authorized to assign clients';
  end if;
  if not exists(select 1 from public.app_users u where u.firebase_uid = p_employee_uid and u.is_active and u.role = 'employee') then
    raise exception 'Target employee is missing, inactive, or not an employee';
  end if;
  if coalesce(array_length(p_client_ids,1),0) = 0 then return 0; end if;

  perform set_config('codex.assignment_rpc','on',true);

  update public.client_assignments
     set unassigned_at = now()
   where client_id = any(p_client_ids) and unassigned_at is null;

  update public.clients
     set assigned_to_user_id = p_employee_uid, updated_at = now()
   where id = any(p_client_ids) and not is_archived;
  get diagnostics affected = row_count;

  insert into public.client_assignments(client_id,employee_uid,assigned_by_uid,assignment_note)
  select c.id,p_employee_uid,public.current_firebase_uid(),p_note
    from public.clients c
   where c.id = any(p_client_ids) and not c.is_archived;
  return affected;
end $$;
revoke all on function public.assign_clients_bulk(uuid[],text,text) from public, anon;
grant execute on function public.assign_clients_bulk(uuid[],text,text) to authenticated;

-- Record exports from the trusted application/server after the query has passed RLS.
create or replace function public.log_client_export(p_export_type text, p_row_count integer, p_filters jsonb default '{}'::jsonb)
returns uuid
language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if p_export_type not in ('assigned_clients','all_clients','client_import_errors','report') then raise exception 'Invalid export type'; end if;
  if p_row_count < 0 then raise exception 'Invalid row count'; end if;
  if p_export_type = 'all_clients' and public.current_codex_role() not in ('admin','manager') then raise exception 'Not authorized to export all clients'; end if;
  insert into public.data_export_logs(exported_by_uid,export_type,row_count,filters)
  values(public.current_firebase_uid(),p_export_type,p_row_count,coalesce(p_filters,'{}'::jsonb)) returning id into new_id;
  return new_id;
end $$;
revoke all on function public.log_client_export(text,integer,jsonb) from public, anon;
grant execute on function public.log_client_export(text,integer,jsonb) to authenticated;
