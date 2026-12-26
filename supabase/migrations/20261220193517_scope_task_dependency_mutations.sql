-- Scope task dependency mutations to tasks the actor can manage.
-- Members may manage dependencies only for their own assigned/created tasks;
-- team managers may manage all. The current app replaces dependency sets by
-- DELETE + INSERT, so direct UPDATE is intentionally unavailable.

begin;

drop policy if exists task_dependencies_insert on public.task_dependencies;
create policy task_dependencies_insert
on public.task_dependencies
for insert
to authenticated
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('tasks.view')
  and private.has_codex_permission('tasks.manage')
  and created_by_uid = private.current_firebase_uid()
  and (
    private.has_codex_permission('tasks.manage_team')
    or (
      exists (
        select 1 from public.tasks t
         where t.id = task_dependencies.task_id
           and (
             t.assigned_to_uid = private.current_firebase_uid()
             or t.created_by_uid = private.current_firebase_uid()
           )
      )
      and exists (
        select 1 from public.tasks predecessor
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
  and private.has_codex_permission('tasks.view')
  and private.has_codex_permission('tasks.manage')
  and (
    private.has_codex_permission('tasks.manage_team')
    or exists (
      select 1 from public.tasks t
       where t.id = task_dependencies.task_id
         and (
           t.assigned_to_uid = private.current_firebase_uid()
           or t.created_by_uid = private.current_firebase_uid()
         )
    )
  )
);

drop policy if exists task_dependencies_update on public.task_dependencies;
revoke update on table public.task_dependencies from public, anon, authenticated;
grant select, insert, delete on table public.task_dependencies to authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.task_dependencies', 'UPDATE') then
    raise exception 'Direct task dependency UPDATE must remain unavailable';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'task_dependencies'
       and policyname = 'task_dependencies_insert'
       and cmd = 'INSERT'
       and with_check like '%created_by_uid%'
       and with_check like '%tasks.manage_team%'
  ) then
    raise exception 'Scoped task dependency INSERT policy is missing';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'task_dependencies'
       and policyname = 'task_dependencies_delete'
       and cmd = 'DELETE'
       and qual like '%tasks.manage_team%'
  ) then
    raise exception 'Scoped task dependency DELETE policy is missing';
  end if;
end;
$verification$;

commit;
