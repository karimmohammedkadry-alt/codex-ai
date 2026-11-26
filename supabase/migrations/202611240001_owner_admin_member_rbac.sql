-- CODEX Phase 41.2 — Owner / Admin / Member roles and granular permissions.
-- Apply AFTER 202611200001_initial_codex_schema.sql and 202611200002_security_hardening.sql.
-- The compatibility function current_codex_role() deliberately returns legacy role
-- labels so existing RLS policies retain their established scope during this migration.

begin;

-- 1) Move persisted business roles to the approved three-role vocabulary.
alter table public.app_users drop constraint if exists app_users_role_check;
alter table public.roles drop constraint if exists roles_role_key_check;

update public.app_users set role = case role
  when 'admin' then 'owner'
  when 'manager' then 'admin'
  when 'employee' then 'member'
  when 'owner' then 'owner'
  when 'member' then 'member'
  else 'member'
end;

-- Rebuild the three seed role rows. No application data references roles.role_key yet.
delete from public.roles;
insert into public.roles(role_key, display_name, description) values
 ('owner','Owner','المالك — تحكم كامل في النظام والمستخدمين والصلاحيات'),
 ('admin','Admin','مدير — إدارة التشغيل والفريق دون التحكم في المالك أو صلاحيات المستخدمين'),
 ('member','Member','عضو — الوصول التشغيلي وفق الصلاحيات الممنوحة والمهام المسندة')
on conflict (role_key) do update set display_name = excluded.display_name, description = excluded.description;

alter table public.app_users alter column role set default 'member';
alter table public.app_users add constraint app_users_role_check check (role in ('owner','admin','member'));
alter table public.roles add constraint roles_role_key_check check (role_key in ('owner','admin','member'));

-- 2) Preserve the historical RLS behavior while moving the application vocabulary.
-- Old admin => Owner; old manager => Admin; old employee => Member.
create or replace function public.current_codex_role_key() returns text
language sql stable security definer set search_path = public as $$
  select coalesce((
    select u.role from public.app_users u
    where u.firebase_uid = public.current_firebase_uid() and u.is_active = true
  ), 'disabled')
$$;

create or replace function public.current_codex_role() returns text
language sql stable security definer set search_path = public as $$
  select case public.current_codex_role_key()
    when 'owner' then 'admin'
    when 'admin' then 'manager'
    when 'member' then 'employee'
    else 'disabled'
  end
$$;

-- 3) Canonical permission catalogue and role defaults.
insert into public.permissions(permission_key, description) values
 ('home.view','عرض الصفحة الرئيسية'),
 ('clients.view','عرض العملاء ضمن نطاق الوصول'),
 ('clients.view_all','عرض قاعدة العملاء بالكامل'),
 ('clients.update_assigned','تعديل بيانات العملاء المخصصين'),
 ('clients.delete','حذف العملاء'),
 ('clients.export_all','تصدير قاعدة العملاء بالكامل'),
 ('reports.view_all','عرض تقارير الفريق بالكامل'),
 ('crm.manage','إضافة وتعديل أنشطة CRM ضمن النطاق المسموح'),
 ('crm.delete','حذف أنشطة CRM'),
 ('tasks.manage_team','إدارة مهام الفريق'),
 ('messages.team_announce','إرسال إعلانات للفريق'),
 ('clients.manage','إضافة وتعديل العملاء'),
 ('clients.import','استيراد العملاء'),
 ('clients.assign','توزيع العملاء على أعضاء الفريق'),
 ('crm.view','عرض أنشطة CRM'),
 ('tasks.view','عرض المهام'),
 ('tasks.manage','إدارة المهام'),
 ('projects.view','عرض المشروعات'),
 ('projects.manage','إدارة المشروعات'),
 ('team.view','عرض الفريق'),
 ('users.manage','إدارة المستخدمين والأدوار والصلاحيات'),
 ('reports.view','عرض التقارير'),
 ('settings.view','عرض الإعدادات الشخصية'),
 ('settings.manage','إدارة إعدادات النظام'),
 ('notifications.view','عرض الإشعارات'),
 ('audit.view','عرض سجل المراجعة')
on conflict (permission_key) do update set description = excluded.description;

create table if not exists public.role_permissions (
  role_key text not null references public.roles(role_key) on update cascade on delete cascade,
  permission_key text not null references public.permissions(permission_key) on update cascade on delete cascade,
  is_allowed boolean not null default false,
  primary key(role_key, permission_key)
);

-- Baseline matrix: Owner is unconditional; Admin has operational management;
-- Member has day-to-day access only. Per-user overrides are applied afterward.
insert into public.role_permissions(role_key, permission_key, is_allowed)
select r.role_key, p.permission_key,
  case
    when r.role_key = 'owner' then true
    when r.role_key = 'admin' then p.permission_key in (
      'home.view','clients.view','clients.view_all','clients.update_assigned','clients.manage','clients.import','clients.assign','clients.export_all','reports.view_all','crm.manage','crm.delete','tasks.manage_team','messages.team_announce','tasks.manage',
      'crm.view','tasks.view','tasks.manage','projects.view','projects.manage',
      'team.view','reports.view','settings.view','notifications.view'
    )
    else p.permission_key in (
      'home.view','clients.view','clients.update_assigned','crm.view','crm.manage',
      'tasks.view','tasks.manage','projects.view','reports.view','settings.view','notifications.view'
    )
  end
from public.roles r cross join public.permissions p
on conflict (role_key, permission_key) do update set is_allowed = excluded.is_allowed;

alter table public.role_permissions enable row level security;
drop policy if exists role_permissions_read_active on public.role_permissions;
create policy role_permissions_read_active on public.role_permissions
  for select to authenticated using (public.is_active_codex_user());
revoke insert, update, delete on public.role_permissions from anon, authenticated;
grant select on public.role_permissions to authenticated;

-- 4) Effective permission resolution: explicit user override wins over role baseline.
-- Owner always wins and cannot be restricted by an override.
create or replace function public.has_codex_permission(p_permission_key text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid text := public.current_firebase_uid();
  v_role text := public.current_codex_role_key();
  v_override boolean;
  v_default boolean;
begin
  if v_uid is null or v_role = 'disabled' then return false; end if;
  if v_role = 'owner' then return true; end if;
  select o.is_allowed into v_override
    from public.user_permission_overrides o
   where o.firebase_uid = v_uid and o.permission_key = p_permission_key;
  if found then return v_override; end if;
  select rp.is_allowed into v_default
    from public.role_permissions rp
   where rp.role_key = v_role and rp.permission_key = p_permission_key;
  return coalesce(v_default, false);
end
$$;
revoke all on function public.has_codex_permission(text) from public, anon;
grant execute on function public.has_codex_permission(text) to authenticated;

-- 5) Only Owner can change another user's role or explicit permission overrides.
-- No direct client writes to override rows; all changes go through a validated RPC.
drop policy if exists overrides_admin_all on public.user_permission_overrides;
create policy overrides_owner_read on public.user_permission_overrides
  for select to authenticated using (public.current_codex_role_key() = 'owner');
revoke insert, update, delete on public.user_permission_overrides from anon, authenticated;
grant select on public.user_permission_overrides to authenticated;

create or replace function public.set_codex_user_permission(
  p_target_uid text,
  p_permission_key text,
  p_is_allowed boolean
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_before boolean;
begin
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can manage user permissions' using errcode = '42501';
  end if;
  if p_target_uid is null or p_target_uid = public.current_firebase_uid() then
    raise exception 'Owner cannot edit their own permission overrides';
  end if;
  if not exists(select 1 from public.app_users where firebase_uid = p_target_uid and is_active and role <> 'owner') then
    raise exception 'Target user must exist, be active, and not be an Owner';
  end if;
  if not exists(select 1 from public.permissions where permission_key = p_permission_key) then
    raise exception 'Unknown permission key';
  end if;
  select is_allowed into v_before from public.user_permission_overrides
   where firebase_uid = p_target_uid and permission_key = p_permission_key;
  insert into public.user_permission_overrides(firebase_uid, permission_key, is_allowed, granted_by)
  values (p_target_uid, p_permission_key, p_is_allowed, public.current_firebase_uid())
  on conflict(firebase_uid, permission_key) do update
    set is_allowed = excluded.is_allowed, granted_by = excluded.granted_by, created_at = now();
  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (public.current_firebase_uid(), 'permission.override.set', 'user_permission', p_target_uid,
    case when v_before is null then null else jsonb_build_object('permission_key',p_permission_key,'is_allowed',v_before) end,
    jsonb_build_object('permission_key',p_permission_key,'is_allowed',p_is_allowed));
end
$$;
revoke all on function public.set_codex_user_permission(text,text,boolean) from public, anon;
grant execute on function public.set_codex_user_permission(text,text,boolean) to authenticated;

create or replace function public.clear_codex_user_permission(
  p_target_uid text,
  p_permission_key text
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_before boolean;
begin
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can manage user permissions' using errcode = '42501';
  end if;
  if p_target_uid is null or p_target_uid = public.current_firebase_uid() then
    raise exception 'Owner cannot edit their own permission overrides';
  end if;
  if exists(select 1 from public.app_users where firebase_uid = p_target_uid and role = 'owner') then
    raise exception 'Owner permission overrides are not applicable';
  end if;
  delete from public.user_permission_overrides
   where firebase_uid = p_target_uid and permission_key = p_permission_key
   returning is_allowed into v_before;
  if found then
    insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
    values (public.current_firebase_uid(), 'permission.override.cleared', 'user_permission', p_target_uid,
      jsonb_build_object('permission_key',p_permission_key,'is_allowed',v_before), null);
  end if;
end
$$;
revoke all on function public.clear_codex_user_permission(text,text) from public, anon;
grant execute on function public.clear_codex_user_permission(text,text) to authenticated;

create or replace function public.set_codex_user_role(
  p_target_uid text,
  p_role_key text
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_owner_count integer;
  v_old_role text;
begin
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can change user roles' using errcode = '42501';
  end if;
  if p_target_uid is null or p_target_uid = public.current_firebase_uid() then
    raise exception 'Owner cannot change their own role';
  end if;
  if p_role_key is null or p_role_key not in ('owner','admin','member') then
    raise exception 'Invalid CODEX role';
  end if;
  select role into v_old_role from public.app_users where firebase_uid = p_target_uid;
  if not found then raise exception 'Target user does not exist'; end if;
  if p_role_key <> 'owner' then
    select count(*) into v_owner_count from public.app_users where role = 'owner' and is_active;
    if v_owner_count <= 1 and exists(select 1 from public.app_users where firebase_uid = p_target_uid and role = 'owner' and is_active) then
      raise exception 'Cannot demote or deactivate the last active Owner';
    end if;
  end if;
  update public.app_users set role = p_role_key, updated_at = now() where firebase_uid = p_target_uid;
  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (public.current_firebase_uid(), 'user.role.changed', 'app_user', p_target_uid,
    jsonb_build_object('role',v_old_role), jsonb_build_object('role',p_role_key));
end
$$;
revoke all on function public.set_codex_user_role(text,text) from public, anon;

grant execute on function public.set_codex_user_role(text,text) to authenticated;

create or replace function public.set_codex_user_active(
  p_target_uid text,
  p_is_active boolean
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_owner_count integer;
  v_target_role text;
  v_old_active boolean;
begin
  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Only Owner can activate or deactivate users' using errcode = '42501';
  end if;
  if p_target_uid is null or p_target_uid = public.current_firebase_uid() then
    raise exception 'Owner cannot change their own active status';
  end if;
  select role, is_active into v_target_role, v_old_active from public.app_users where firebase_uid = p_target_uid;
  if not found then raise exception 'Target user does not exist'; end if;
  if v_target_role = 'owner' and not p_is_active then
    select count(*) into v_owner_count from public.app_users
      where role = 'owner' and is_active and firebase_uid <> p_target_uid;
    if v_owner_count = 0 then raise exception 'Cannot deactivate the last active Owner'; end if;
  end if;
  update public.app_users set is_active = p_is_active, updated_at = now()
   where firebase_uid = p_target_uid;
  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (public.current_firebase_uid(), 'user.active.changed', 'app_user', p_target_uid,
    jsonb_build_object('is_active',v_old_active), jsonb_build_object('is_active',p_is_active));
end
$$;
revoke all on function public.set_codex_user_active(text,boolean) from public, anon;
grant execute on function public.set_codex_user_active(text,boolean) to authenticated;

-- 6) Guard direct role edits and deactivation from bypassing last-Owner protection.
create or replace function public.guard_codex_owner_integrity() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_owner_count integer;
begin
  if old.firebase_uid = public.current_firebase_uid() and old.role = 'owner' and new.role <> 'owner' then
    raise exception 'Owner cannot change their own role';
  end if;
  if old.role = 'owner' and (new.role <> 'owner' or new.is_active = false) then
    select count(*) into v_owner_count from public.app_users
      where role = 'owner' and is_active and firebase_uid <> old.firebase_uid;
    if v_owner_count = 0 then
      raise exception 'The system must retain at least one active Owner';
    end if;
  end if;
  new.updated_at = now();
  return new;
end
$$;
drop trigger if exists trg_guard_codex_owner_integrity on public.app_users;
create trigger trg_guard_codex_owner_integrity
before update on public.app_users for each row execute function public.guard_codex_owner_integrity();

-- Role and activation changes are possible only through the validated security-definer RPC.
revoke update, delete on public.app_users from anon, authenticated;
grant update(full_name, email, job_title, department, avatar_path) on public.app_users to authenticated;


-- 5) Make the effective permission matrix authoritative for high-value RLS paths.
-- Client visibility remains assignment-scoped for Members unless clients.view_all is granted.
drop policy if exists clients_select_scoped on public.clients;
create policy clients_select_scoped on public.clients for select to authenticated using (
  public.has_codex_permission('clients.view') and (
    public.has_codex_permission('clients.view_all')
    or (not is_archived and assigned_to_user_id = public.current_firebase_uid())
  )
);
drop policy if exists clients_insert_admin_manager on public.clients;
create policy clients_insert_authorized on public.clients for insert to authenticated with check (
  public.has_codex_permission('clients.manage') and created_by_user_id = public.current_firebase_uid()
);
drop policy if exists clients_update_scoped on public.clients;
create policy clients_update_permission_scoped on public.clients for update to authenticated using (
  public.has_codex_permission('clients.view') and (public.has_codex_permission('clients.manage')
  or (public.has_codex_permission('clients.update_assigned') and not is_archived and assigned_to_user_id = public.current_firebase_uid()))
) with check (
  public.has_codex_permission('clients.view') and (public.has_codex_permission('clients.manage')
  or (public.has_codex_permission('clients.update_assigned') and not is_archived and assigned_to_user_id = public.current_firebase_uid()))
);
drop policy if exists clients_delete_admin_only on public.clients;
create policy clients_delete_permission on public.clients for delete to authenticated using (
  public.has_codex_permission('clients.delete')
);

-- CRM access and mutations are permission-gated while preserving assigned-client scope.
drop policy if exists client_activities_select_scoped on public.client_activities;
create policy client_activities_select_permission on public.client_activities for select to authenticated using (
  public.has_codex_permission('crm.view') and (
    public.has_codex_permission('clients.view_all') or public.is_assigned_client(client_id)
  )
);
drop policy if exists client_activities_insert_scoped on public.client_activities;
create policy client_activities_insert_permission on public.client_activities for insert to authenticated with check (
  public.has_codex_permission('crm.manage') and performed_by_uid = public.current_firebase_uid()
  and (public.has_codex_permission('clients.view_all') or public.is_assigned_client(client_id))
);
drop policy if exists client_activities_update_scoped on public.client_activities;
create policy client_activities_update_permission on public.client_activities for update to authenticated using (
  public.has_codex_permission('crm.view') and public.has_codex_permission('crm.manage') and (public.has_codex_permission('clients.view_all') or public.is_assigned_client(client_id))
) with check (
  public.has_codex_permission('crm.view') and public.has_codex_permission('crm.manage') and (public.has_codex_permission('clients.view_all') or public.is_assigned_client(client_id))
);
drop policy if exists client_activities_delete_admin_manager on public.client_activities;
create policy client_activities_delete_permission on public.client_activities for delete to authenticated using (
  public.has_codex_permission('crm.delete')
);

-- Projects and tasks use the same effective permissions as the application.
drop policy if exists projects_select_team on public.projects;
create policy projects_select_permission on public.projects for select to authenticated using (
  public.has_codex_permission('projects.view') and (
    public.has_codex_permission('projects.manage') or owner_uid = public.current_firebase_uid()
    or exists(select 1 from public.project_members pm where pm.project_id = id and pm.employee_uid = public.current_firebase_uid())
  )
);
drop policy if exists projects_manage_admin_manager on public.projects;
create policy projects_manage_permission on public.projects for all to authenticated
  using (public.has_codex_permission('projects.manage'))
  with check (public.has_codex_permission('projects.manage'));
drop policy if exists project_members_select_team on public.project_members;
create policy project_members_select_permission on public.project_members for select to authenticated using (
  public.has_codex_permission('team.view') or employee_uid = public.current_firebase_uid()
);
drop policy if exists project_members_manage_admin_manager on public.project_members;
create policy project_members_manage_permission on public.project_members for all to authenticated
  using (public.has_codex_permission('projects.manage'))
  with check (public.has_codex_permission('projects.manage'));

drop policy if exists tasks_select_scoped on public.tasks;
create policy tasks_select_permission on public.tasks for select to authenticated using (
  public.has_codex_permission('tasks.view') and (
    public.has_codex_permission('tasks.manage_team') or assigned_to_uid = public.current_firebase_uid()
    or created_by_uid = public.current_firebase_uid()
  )
);
drop policy if exists tasks_insert_manager_or_self on public.tasks;
create policy tasks_insert_permission on public.tasks for insert to authenticated with check (
  (public.has_codex_permission('tasks.manage_team') and created_by_uid = public.current_firebase_uid())
  or (public.has_codex_permission('tasks.manage') and created_by_uid = public.current_firebase_uid() and assigned_to_uid = public.current_firebase_uid())
);
drop policy if exists tasks_update_scoped on public.tasks;
create policy tasks_update_permission on public.tasks for update to authenticated
  using (public.has_codex_permission('tasks.manage') and (public.has_codex_permission('tasks.manage_team') or assigned_to_uid = public.current_firebase_uid()))
  with check (public.has_codex_permission('tasks.manage') and (public.has_codex_permission('tasks.manage_team') or assigned_to_uid = public.current_firebase_uid()));
drop policy if exists tasks_delete_admin_manager on public.tasks;
create policy tasks_delete_permission on public.tasks for delete to authenticated using (
  public.has_codex_permission('tasks.manage_team')
);

-- Management reads and settings writes are separately permission-gated.
drop policy if exists users_select_self_or_management on public.app_users;
create policy users_select_self_or_authorized on public.app_users for select to authenticated using (
  firebase_uid = public.current_firebase_uid() or public.has_codex_permission('team.view')
  or public.has_codex_permission('users.manage')
);
drop policy if exists users_admin_all on public.app_users;
create policy users_owner_manage on public.app_users for all to authenticated
  using (public.current_codex_role_key() = 'owner')
  with check (public.current_codex_role_key() = 'owner');
drop policy if exists settings_read_management on public.app_settings;
create policy settings_read_permission on public.app_settings for select to authenticated using (
  public.has_codex_permission('settings.manage') or public.has_codex_permission('team.view')
);
drop policy if exists settings_write_admin on public.app_settings;
create policy settings_write_permission on public.app_settings for all to authenticated
  using (public.has_codex_permission('settings.manage'))
  with check (public.has_codex_permission('settings.manage'));


-- Import/export, reporting, audit and messaging policies also consume effective permissions.
drop policy if exists import_batches_read_management on public.client_import_batches;
create policy import_batches_read_permission on public.client_import_batches for select to authenticated using (
  public.has_codex_permission('clients.import')
);
drop policy if exists import_rows_read_management on public.client_import_rows;
create policy import_rows_read_permission on public.client_import_rows for select to authenticated using (
  public.has_codex_permission('clients.import')
);
drop policy if exists assignments_select_scoped on public.client_assignments;
create policy assignments_select_permission on public.client_assignments for select to authenticated using (
  public.has_codex_permission('clients.assign') or employee_uid = public.current_firebase_uid()
);
drop policy if exists kpi_definitions_read on public.kpi_definitions;
create policy kpi_definitions_read_permission on public.kpi_definitions for select to authenticated using (
  public.has_codex_permission('reports.view')
);
drop policy if exists kpi_definitions_admin_manager on public.kpi_definitions;
create policy kpi_definitions_manage_permission on public.kpi_definitions for all to authenticated
  using (public.has_codex_permission('reports.view_all'))
  with check (public.has_codex_permission('reports.view_all'));
drop policy if exists kpi_entries_select_scoped on public.kpi_entries;
create policy kpi_entries_select_permission on public.kpi_entries for select to authenticated using (
  public.has_codex_permission('reports.view') and (
    public.has_codex_permission('reports.view_all') or employee_uid = public.current_firebase_uid()
  )
);
drop policy if exists kpi_entries_manage_admin_manager on public.kpi_entries;
create policy kpi_entries_manage_permission on public.kpi_entries for all to authenticated
  using (public.has_codex_permission('reports.view_all'))
  with check (public.has_codex_permission('reports.view_all'));
drop policy if exists export_logs_select_admin_manager on public.data_export_logs;
create policy export_logs_select_permission on public.data_export_logs for select to authenticated using (
  (public.has_codex_permission('clients.export_all') and export_type = 'all_clients')
  or exported_by_uid = public.current_firebase_uid()
);
drop policy if exists audit_logs_select_admin_manager on public.audit_logs;
create policy audit_logs_select_permission on public.audit_logs for select to authenticated using (
  public.has_codex_permission('audit.view')
);
drop policy if exists messages_insert_authorized on public.internal_messages;
create policy messages_insert_permission on public.internal_messages for insert to authenticated with check (
  public.is_active_codex_user() and sender_uid = public.current_firebase_uid() and (
    (team_wide = false and recipient_uid is not null)
    or (team_wide = true and recipient_uid is null and public.has_codex_permission('messages.team_announce'))
  )
);
drop policy if exists messages_select_participants on public.internal_messages;
create policy messages_select_permission on public.internal_messages for select to authenticated using (
  public.is_active_codex_user() and (
    sender_uid = public.current_firebase_uid() or recipient_uid = public.current_firebase_uid()
    or (team_wide and public.has_codex_permission('team.view'))
  )
);


-- Storage permissions follow the same role/override policy; each Member remains folder-scoped.
drop policy if exists codex_storage_read_scoped on storage.objects;
create policy codex_storage_read_permission on storage.objects for select to authenticated using (
  bucket_id = 'codex-private' and (
    public.has_codex_permission('clients.import') or public.has_codex_permission('team.view')
    or (storage.foldername(name))[1] = public.current_firebase_uid()
  )
);
drop policy if exists codex_storage_upload_scoped on storage.objects;
create policy codex_storage_upload_permission on storage.objects for insert to authenticated with check (
  bucket_id = 'codex-private' and (storage.foldername(name))[1] = public.current_firebase_uid()
  and (public.has_codex_permission('clients.import') or public.has_codex_permission('clients.manage'))
);
drop policy if exists codex_storage_delete_admin on storage.objects;
create policy codex_storage_delete_permission on storage.objects for delete to authenticated using (
  bucket_id = 'codex-private' and public.has_codex_permission('clients.import')
);

-- The bulk assignment RPC now uses the effective permission and targets Members.
create or replace function public.assign_clients_bulk(p_client_ids uuid[], p_employee_uid text, p_note text default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  affected integer;
begin
  if not public.has_codex_permission('clients.assign') then
    raise exception 'Not authorized to assign clients' using errcode = '42501';
  end if;
  if not exists(select 1 from public.app_users u where u.firebase_uid = p_employee_uid and u.is_active and u.role = 'member') then
    raise exception 'Target Member is missing, inactive, or not a Member';
  end if;
  if coalesce(array_length(p_client_ids,1),0) = 0 then return 0; end if;
  update public.client_assignments set unassigned_at = now()
   where client_id = any(p_client_ids) and unassigned_at is null;
  update public.clients set assigned_to_user_id = p_employee_uid, updated_at = now()
   where id = any(p_client_ids) and not is_archived;
  get diagnostics affected = row_count;
  insert into public.client_assignments(client_id,employee_uid,assigned_by_uid,assignment_note)
  select c.id,p_employee_uid,public.current_firebase_uid(),p_note
    from public.clients c where c.id = any(p_client_ids) and not c.is_archived;
  return affected;
end
$$;
revoke all on function public.assign_clients_bulk(uuid[],text,text) from public, anon;
grant execute on function public.assign_clients_bulk(uuid[],text,text) to authenticated;

comment on function public.has_codex_permission(text) is
  'Resolves effective permission from Owner override, per-user override, then role baseline. RLS must call this for granular authorization.';
comment on table public.user_permission_overrides is
  'Owner-managed per-user allow/deny overrides. Never writable directly by Flutter; use validated security-definer RPCs.';
comment on table public.role_permissions is
  'Default permission matrix for Owner, Admin, and Member.';

commit;
