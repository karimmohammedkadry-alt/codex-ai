-- Align dependency reads with active-account and task-view permissions.
-- Development branch only; no Production changes are made by this commit.

begin;

drop policy if exists task_dependencies_read on public.task_dependencies;

create policy task_dependencies_read
on public.task_dependencies
for select
to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('tasks.view')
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

do $verification$
begin
  if not exists (
    select 1
      from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'task_dependencies'
       and policyname = 'task_dependencies_read'
       and cmd = 'SELECT'
       and qual like '%is_active_codex_account%'
       and qual like '%tasks.view%'
  ) then
    raise exception 'Task dependency read scope verification failed';
  end if;
end;
$verification$;

commit;
