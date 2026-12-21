-- Align task deletion, dependency management, and attachment deletion with
-- the explicit permission model used by the Flutter task workspace.
-- This migration is development-branch source only; do not apply to Production
-- without separate, explicit approval.

begin;

-- Task deletion is a team-management operation. The initial role-based policy
-- allowed every admin/manager role to delete regardless of tasks.manage_team.
drop policy if exists tasks_delete_admin_manager on public.tasks;
drop policy if exists tasks_delete_team_manager on public.tasks;
create policy tasks_delete_team_manager
on public.tasks
for delete
to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('tasks.manage')
  and private.has_codex_permission('tasks.manage_team')
);

-- Earlier workflow-foundation migrations created a permissive FOR ALL policy.
-- PostgreSQL combines permissive policies with OR, so leaving it in place would
-- bypass the scoped INSERT/DELETE policies below. Remove it explicitly.
drop policy if exists task_dependencies_manage on public.task_dependencies;

-- The task workspace is intentionally reachable with tasks.manage alone.
-- Dependency reads and mutations must therefore not additionally require
-- tasks.view for a manager who is already authorized to manage that task.
drop policy if exists task_dependencies_read on public.task_dependencies;
create policy task_dependencies_read
on public.task_dependencies
for select
to authenticated
using (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('tasks.view')
    or private.has_codex_permission('tasks.manage')
  )
  and exists (
    select 1
      from public.tasks t
     where t.id = task_dependencies.task_id
       and (
         private.has_codex_permission('tasks.manage_team')
         or t.assigned_to_uid = private.current_firebase_uid()
         or t.created_by_uid = private.current_firebase_uid()
       )
  )
);

drop policy if exists task_dependencies_insert on public.task_dependencies;
create policy task_dependencies_insert
on public.task_dependencies
for insert
to authenticated
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('tasks.manage')
  and created_by_uid = private.current_firebase_uid()
  and (
    private.has_codex_permission('tasks.manage_team')
    or (
      exists (
        select 1
          from public.tasks t
         where t.id = task_dependencies.task_id
           and (
             t.assigned_to_uid = private.current_firebase_uid()
             or t.created_by_uid = private.current_firebase_uid()
           )
      )
      and exists (
        select 1
          from public.tasks predecessor
         where predecessor.id = task_dependencies.depends_on_task_id
           and (
             predecessor.assigned_to_uid = private.current_firebase_uid()
             or predecessor.created_by_uid = private.current_firebase_uid()
           )
      )
    )
  )
);

drop policy if exists task_dependencies_delete on public.task_dependencies;
create policy task_dependencies_delete
on public.task_dependencies
for delete
to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('tasks.manage')
  and exists (
    select 1
      from public.tasks t
     where t.id = task_dependencies.task_id
       and (
         private.has_codex_permission('tasks.manage_team')
         or t.assigned_to_uid = private.current_firebase_uid()
         or t.created_by_uid = private.current_firebase_uid()
       )
  )
);

-- Attachment metadata and its private Storage object must share the same
-- team-manager deletion authority. There is currently no employee-facing
-- attachment-delete control, so uploader-only metadata deletion is not exposed.
drop policy if exists task_attachments_delete on public.task_attachments;
drop policy if exists task_attachments_delete_team_manager on public.task_attachments;
create policy task_attachments_delete_team_manager
on public.task_attachments
for delete
to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('tasks.manage')
  and private.has_codex_permission('tasks.manage_team')
  and exists (
    select 1
      from public.tasks t
     where t.id = task_attachments.task_id
  )
);

drop policy if exists codex_task_files_delete on storage.objects;
create policy codex_task_files_delete
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'codex-task-files'
  and private.is_active_codex_account()
  and private.has_codex_permission('tasks.manage')
  and private.has_codex_permission('tasks.manage_team')
  and exists (
    select 1
      from public.task_attachments a
      join public.tasks t on t.id = a.task_id
     where a.storage_path = storage.objects.name
  )
);

do $verification$
begin
  if exists (
    select 1
      from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'tasks'
       and policyname = 'tasks_delete_admin_manager'
  ) then
    raise exception 'Legacy role-based task deletion policy remains';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'tasks'
       and policyname = 'tasks_delete_team_manager'
       and cmd = 'DELETE'
       and qual like '%tasks.manage_team%'
  ) then
    raise exception 'Permission-scoped task deletion policy is missing';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'task_dependencies'
       and policyname = 'task_dependencies_read'
       and cmd = 'SELECT'
       and qual like '%tasks.manage%'
  ) then
    raise exception 'Task-manager dependency read policy is missing';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'task_attachments'
       and policyname = 'task_attachments_delete_team_manager'
       and cmd = 'DELETE'
       and qual like '%tasks.manage_team%'
  ) then
    raise exception 'Permission-scoped attachment deletion policy is missing';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_policies
     where schemaname = 'storage'
       and tablename = 'objects'
       and policyname = 'codex_task_files_delete'
       and cmd = 'DELETE'
       and qual like '%tasks.manage_team%'
       and qual like '%task_attachments%'
  ) then
    raise exception 'Task-file Storage deletion must be linked to attachment metadata';
  end if;
end;
$verification$;

commit;
