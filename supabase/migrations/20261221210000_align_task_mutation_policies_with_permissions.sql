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

-- Prevent task deletion from cascading away attachment metadata while
-- leaving the corresponding private Storage objects behind. Team managers
-- must remove each object through the Storage API before deleting its row.
create or replace function private.prevent_task_delete_with_attachments()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if exists (
    select 1
      from public.task_attachments a
     where a.task_id = old.id
  ) then
    raise exception 'Remove task attachments before deleting this task'
      using errcode = '23503';
  end if;
  return old;
end;
$function$;

revoke all on function private.prevent_task_delete_with_attachments() from public, anon, authenticated;
drop trigger if exists tasks_prevent_delete_with_attachments on public.tasks;
create trigger tasks_prevent_delete_with_attachments
before delete on public.tasks
for each row
execute function private.prevent_task_delete_with_attachments();

-- Metadata may only be removed after the matching Storage object has been
-- removed. This makes the UI's Storage-first, metadata-second flow enforceable
-- even when a client calls the table API directly.
create or replace function private.prevent_task_attachment_metadata_delete_before_storage_cleanup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if exists (
    select 1
      from storage.objects o
     where o.bucket_id = 'codex-task-files'
       and o.name = old.storage_path
  ) then
    raise exception 'Remove the task file from Storage before deleting its attachment record'
      using errcode = '23503';
  end if;
  return old;
end;
$function$;

revoke all on function private.prevent_task_attachment_metadata_delete_before_storage_cleanup() from public, anon, authenticated;
drop trigger if exists task_attachments_require_storage_cleanup on public.task_attachments;
create trigger task_attachments_require_storage_cleanup
before delete on public.task_attachments
for each row
execute function private.prevent_task_attachment_metadata_delete_before_storage_cleanup();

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

  if not exists (
    select 1
      from pg_catalog.pg_trigger tr
      join pg_catalog.pg_class tbl on tbl.oid = tr.tgrelid
      join pg_catalog.pg_namespace ns on ns.oid = tbl.relnamespace
     where tr.tgname = 'tasks_prevent_delete_with_attachments'
       and ns.nspname = 'public'
       and tbl.relname = 'tasks'
       and not tr.tgisinternal
  ) then
    raise exception 'Task deletion must be blocked while attachment records exist';
  end if;

  if not exists (
    select 1
      from pg_catalog.pg_trigger tr
      join pg_catalog.pg_class tbl on tbl.oid = tr.tgrelid
      join pg_catalog.pg_namespace ns on ns.oid = tbl.relnamespace
     where tr.tgname = 'task_attachments_require_storage_cleanup'
       and ns.nspname = 'public'
       and tbl.relname = 'task_attachments'
       and not tr.tgisinternal
  ) then
    raise exception 'Attachment metadata deletion must require Storage cleanup';
  end if;
end;
$verification$;

commit;
