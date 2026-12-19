-- Replace a task's dependency set in one transaction.
-- The table trigger remains the final guard for cross-project edges and cycles.

create or replace function public.set_codex_task_dependencies(
  p_task_id uuid,
  p_dependencies jsonb
)
returns void
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_project_id uuid;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('tasks.manage') then
    raise exception 'Insufficient permissions to manage task dependencies'
      using errcode = '42501';
  end if;

  if p_task_id is null
     or p_dependencies is null
     or pg_catalog.jsonb_typeof(p_dependencies) <> 'array'
     or pg_catalog.jsonb_array_length(p_dependencies) > 50 then
    raise exception 'A task and a valid dependency list are required'
      using errcode = '22023';
  end if;

  select project_id into v_project_id
    from public.tasks
   where id = p_task_id
   for update;

  if not found or v_project_id is null then
    raise exception 'Task not found or task is not linked to a project'
      using errcode = 'P0002';
  end if;

  if exists (
    select 1
      from pg_catalog.jsonb_to_recordset(p_dependencies)
        as d(depends_on_task_id uuid, dependency_type text, lag_minutes integer)
     where d.depends_on_task_id is null
        or d.depends_on_task_id = p_task_id
        or coalesce(d.dependency_type,'finish_to_start') not in
           ('finish_to_start','start_to_start','finish_to_finish','start_to_finish')
        or coalesce(d.lag_minutes,0) < 0
        or coalesce(d.lag_minutes,0) > 525600
  ) then
    raise exception 'Dependency entries contain invalid task IDs, types, or lag values'
      using errcode = '22023';
  end if;

  if (
    select count(*) from pg_catalog.jsonb_to_recordset(p_dependencies)
      as d(depends_on_task_id uuid)
  ) <> (
    select count(distinct d.depends_on_task_id)
      from pg_catalog.jsonb_to_recordset(p_dependencies)
        as d(depends_on_task_id uuid)
  ) then
    raise exception 'A predecessor task can only be selected once'
      using errcode = '22023';
  end if;

  delete from public.task_dependencies
   where task_id = p_task_id;

  insert into public.task_dependencies (
    task_id, depends_on_task_id, dependency_type, lag_minutes, created_by_uid
  )
  select
    p_task_id,
    d.depends_on_task_id,
    coalesce(d.dependency_type,'finish_to_start'),
    coalesce(d.lag_minutes,0),
    v_uid
  from pg_catalog.jsonb_to_recordset(p_dependencies)
    as d(depends_on_task_id uuid, dependency_type text, lag_minutes integer);
end;
$function$;

revoke all on function public.set_codex_task_dependencies(uuid,jsonb) from public, anon;
grant execute on function public.set_codex_task_dependencies(uuid,jsonb) to authenticated;
