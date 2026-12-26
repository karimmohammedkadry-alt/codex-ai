-- Atomically create a project task and, when permitted, add its assignee
-- to the project. If task creation fails, the membership insert rolls back.

create or replace function public.create_codex_project_task_atomically(
  p_project_id uuid,
  p_task jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_project_owner_uid text;
  v_assignee_uid text;
  v_task_id uuid;
  v_is_project_member boolean := false;
  v_can_manage_team boolean := private.has_codex_permission('tasks.manage_team');
begin
  if not private.is_active_codex_account() or v_uid is null then
    raise exception 'An active CODEX account is required.' using errcode = '42501';
  end if;

  if not private.has_codex_permission('tasks.manage') then
    raise exception 'Missing tasks.manage permission.' using errcode = '42501';
  end if;

  if p_project_id is null or p_task is null or pg_catalog.jsonb_typeof(p_task) <> 'object' then
    raise exception 'A project and task object are required.' using errcode = '22023';
  end if;

  select p.owner_uid
    into v_project_owner_uid
    from public.projects p
   where p.id = p_project_id
   for update;

  if not found then
    raise exception 'Project not found.' using errcode = 'P0002';
  end if;

  select exists (
    select 1
      from public.project_members pm
     where pm.project_id = p_project_id
       and pm.employee_uid = v_uid
  )
    into v_is_project_member;

  if not v_can_manage_team
     and v_project_owner_uid <> v_uid
     and not v_is_project_member then
    raise exception 'Only project members or team task managers can create tasks here.'
      using errcode = '42501';
  end if;

  v_assignee_uid := coalesce(nullif(pg_catalog.btrim(p_task->>'assigned_to_uid'), ''), v_uid);

  if v_assignee_uid <> v_uid and not v_can_manage_team then
    raise exception 'Assigning tasks to another employee requires tasks.manage_team.'
      using errcode = '42501';
  end if;

  if nullif(pg_catalog.btrim(p_task->>'title'), '') is null then
    raise exception 'Task title is required.' using errcode = '22023';
  end if;

  -- Preserve the existing UI behavior: add a non-owner assignee as a
  -- project member only when the caller also has projects.manage.
  if v_assignee_uid <> v_project_owner_uid
     and not exists (
       select 1
         from public.project_members pm
        where pm.project_id = p_project_id
          and pm.employee_uid = v_assignee_uid
     )
     and private.has_codex_permission('projects.manage') then
    insert into public.project_members (project_id, employee_uid, added_by_uid)
    values (p_project_id, v_assignee_uid, v_uid)
    on conflict (project_id, employee_uid) do nothing;
  end if;

  insert into public.tasks (
    title,
    description,
    status,
    priority,
    assigned_to_uid,
    project_id,
    created_by_uid,
    start_at,
    due_at
  ) values (
    pg_catalog.btrim(p_task->>'title'),
    nullif(p_task->>'description', ''),
    coalesce(nullif(p_task->>'status', ''), 'todo'),
    coalesce(nullif(p_task->>'priority', ''), 'medium'),
    v_assignee_uid,
    p_project_id,
    v_uid,
    nullif(p_task->>'start_at', '')::timestamptz,
    nullif(p_task->>'due_at', '')::timestamptz
  )
  returning id into v_task_id;

  return v_task_id;
end;
$function$;

revoke all on function public.create_codex_project_task_atomically(uuid, jsonb)
  from public, anon;
grant execute on function public.create_codex_project_task_atomically(uuid, jsonb)
  to authenticated;

comment on function public.create_codex_project_task_atomically(uuid, jsonb) is
  'Creates a project task and conditionally adds its assignee as a project member in one transaction.';
