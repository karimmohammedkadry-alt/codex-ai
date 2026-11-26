-- CODEX System 2.0 — Phase 41.1 security hardening
-- Apply AFTER 202611200001_initial_codex_schema.sql.
-- This migration deliberately closes client-side write paths that must be implemented
-- through trusted server functions in the next backend phase.

-- 1) Inactive / unprovisioned Supabase Auth identities must resolve to NULL, not employee.
-- This prevents disabled accounts from reaching rows through employee-scoped policies.
create or replace function public.current_firebase_uid() returns text
language sql stable security definer set search_path = public, auth as $$
  select case
    when exists (
      select 1 from public.app_users u
      where u.firebase_uid = (select auth.jwt() ->> 'sub')
        and u.is_active = true
    ) then (select auth.jwt() ->> 'sub')
    else null
  end
$$;

create or replace function public.current_codex_role() returns text
language sql stable security definer set search_path = public as $$
  select coalesce((
    select u.role from public.app_users u
    where u.firebase_uid = public.current_firebase_uid()
      and u.is_active = true
  ), 'disabled')
$$;

create or replace function public.is_active_codex_user() returns boolean
language sql stable security definer set search_path = public as $$
  select public.current_firebase_uid() is not null
$$;

-- 2) Restrict settings to management. The old policy exposed all settings to every user.
drop policy if exists settings_read_auth on public.app_settings;
create policy settings_read_management on public.app_settings
  for select to authenticated
  using (public.current_codex_role() in ('admin','manager'));

-- 3) Prevent direct client-side assignment edits. Assignment ownership changes only
-- through assign_clients_bulk(), whose SECURITY DEFINER transaction preserves history.
revoke update on public.clients from authenticated;
grant update (
  full_name, company_name, phone, email, source, status, notes, custom_fields,
  last_contacted_at, next_follow_up_at, is_archived, updated_at
) on public.clients to authenticated;

-- Remove the client-controlled GUC bypass from the old trigger. Ownership is protected
-- by column privileges; creator/archive guards remain in the trigger.
create or replace function public.guard_client_assignment_fields() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.created_by_user_id is distinct from old.created_by_user_id
     and public.current_codex_role() <> 'admin' then
    raise exception 'Only an admin may correct client creator metadata';
  end if;
  if public.current_codex_role() = 'employee' and new.is_archived is distinct from old.is_archived then
    raise exception 'Employees cannot archive clients';
  end if;
  new.updated_at = now();
  return new;
end $$;

-- Replace the original RPC to remove its obsolete, client-settable custom GUC.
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

-- 4) Assignment history is read-only from Flutter. Only the atomic RPC can mutate it.
drop policy if exists assignments_insert_management on public.client_assignments;
drop policy if exists assignments_update_management on public.client_assignments;
revoke insert, update, delete on public.client_assignments from authenticated;
grant select on public.client_assignments to authenticated;

-- 5) Import staging is not a trusted client write surface. A server-side importer will
-- write batches/rows after validating the uploaded workbook in Phase 43.
revoke insert, update, delete on public.client_import_batches from authenticated;
grant select on public.client_import_batches to authenticated;
revoke insert, update, delete on public.client_import_rows from authenticated;
grant select on public.client_import_rows to authenticated;

-- 6) Export logs are audit evidence, not client-authored claims. Remove direct inserts
-- and disable the old RPC which accepted a caller-supplied row_count.
drop policy if exists export_logs_insert_self on public.data_export_logs;
revoke insert, update, delete on public.data_export_logs from authenticated;
grant select on public.data_export_logs to authenticated;
revoke all on function public.log_client_export(text,integer,jsonb) from public, anon, authenticated;

-- 7) Team-wide announcements are management-only; employees may send direct messages.
drop policy if exists messages_insert_self on public.internal_messages;
create policy messages_insert_authorized on public.internal_messages
  for insert to authenticated
  with check (
    public.is_active_codex_user()
    and sender_uid = public.current_firebase_uid()
    and (
      (team_wide = false and recipient_uid is not null)
      or (team_wide = true and recipient_uid is null and public.current_codex_role() in ('admin','manager'))
    )
  );

-- 8) Employees may update their assigned task's progress, but cannot reassign it,
-- rewrite its creator, or attach it to a client outside their own assignment scope.
create or replace function public.guard_task_update_fields() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if public.current_codex_role() = 'employee' then
    if new.assigned_to_uid is distinct from old.assigned_to_uid
       or new.created_by_uid is distinct from old.created_by_uid then
      raise exception 'Employees cannot reassign tasks or change task creator';
    end if;
    if new.client_id is not null and not public.is_assigned_client(new.client_id) then
      raise exception 'Task client must be assigned to the current employee';
    end if;
  end if;
  new.updated_at = now();
  return new;
end $$;
drop trigger if exists trg_guard_task_update_fields on public.tasks;
create trigger trg_guard_task_update_fields before update on public.tasks
  for each row execute function public.guard_task_update_fields();

-- 9) Prevent inactive identities from passing scoped activity/task/project predicates.
create or replace function public.is_assigned_client(p_client_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_active_codex_user() and exists (
    select 1 from public.clients c
    where c.id = p_client_id
      and c.assigned_to_user_id = public.current_firebase_uid()
      and not c.is_archived
  )
$$;

-- Recreate employee-visible policies with an explicit active-user check. Admin/manager
-- predicates already resolve to 'disabled' for inactive/unprovisioned accounts.
drop policy if exists clients_select_scoped on public.clients;
create policy clients_select_scoped on public.clients for select to authenticated using (
  public.is_active_codex_user() and (
    public.current_codex_role() in ('admin','manager')
    or (not is_archived and assigned_to_user_id = public.current_firebase_uid())
  )
);
drop policy if exists clients_update_scoped on public.clients;
create policy clients_update_scoped on public.clients for update to authenticated using (
  public.is_active_codex_user() and (
    public.current_codex_role() in ('admin','manager')
    or (not is_archived and assigned_to_user_id = public.current_firebase_uid())
  )
) with check (
  public.is_active_codex_user() and (
    public.current_codex_role() in ('admin','manager')
    or (not is_archived and assigned_to_user_id = public.current_firebase_uid())
  )
);

-- 10) Make the export log RPC unavailable until a trusted export endpoint exists.
-- The next implementation must fetch through caller RLS, generate the file, then log
-- the actual returned row count from a trusted server function.

comment on table public.data_export_logs is
  'Read-only audit log. Writes are reserved for a trusted export endpoint; do not insert from Flutter.';
comment on table public.client_import_rows is
  'Server-managed staging rows. Client-side writes are revoked until trusted importer is deployed.';
comment on table public.client_assignments is
  'Assignment history. Mutations are performed only by assign_clients_bulk().';

-- Team-wide message reads also require a currently provisioned, active CODEX user.
drop policy if exists messages_select_participants on public.internal_messages;
create policy messages_select_participants on public.internal_messages
  for select to authenticated
  using (
    public.is_active_codex_user()
    and (sender_uid = public.current_firebase_uid()
      or recipient_uid = public.current_firebase_uid()
      or team_wide)
  );
