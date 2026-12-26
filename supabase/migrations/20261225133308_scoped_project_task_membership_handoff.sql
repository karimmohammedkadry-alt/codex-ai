-- Close the project-task assignment handoff without granting projects.manage.
-- The public RPC remains SECURITY INVOKER. Narrow private helpers perform only
-- the project-row lock and the membership insert after validating the task.

create or replace function private.lock_codex_project_for_task_creation(
  p_project_id uuid
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_owner_uid text;
  v_is_member boolean := false;
begin
  if not private.is_active_codex_account()
     or v_uid is null
     or not private.has_codex_permission('tasks.manage') then
    raise exception 'An active account with tasks.manage is required.'
      using errcode = '42501';
  end if;

  select p.owner_uid
    into v_owner_uid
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
    into v_is_member;

  if not private.has_codex_permission('tasks.manage_team')
     and v_owner_uid <> v_uid
     and not v_is_member then
    raise exception 'Only project members or team task managers can create tasks here.'
      using errcode = '42501';
  end if;

  return v_owner_uid;
end;
$function$;

create or replace function private.add_codex_task_assignee_to_project(
  p_project_id uuid,
  p_task_id uuid,
  p_assignee_uid text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_owner_uid text;
  v_task_project_id uuid;
  v_task_assignee_uid text;
  v_task_creator_uid text;
begin
  if not private.is_active_codex_account()
     or v_uid is null
     or not private.has_codex_permission('tasks.manage')
     or not private.has_codex_permission('tasks.manage_team') then
    raise exception 'Team task-management permission is required for membership handoff.'
      using errcode = '42501';
  end if;

  select t.project_id, t.assigned_to_uid, t.created_by_uid
    into v_task_project_id, v_task_assignee_uid, v_task_creator_uid
    from public.tasks t
   where t.id = p_task_id;

  if not found
     or v_task_project_id is distinct from p_project_id
     or v_task_assignee_uid is distinct from p_assignee_uid
     or v_task_creator_uid is distinct from v_uid then
    raise exception 'Project membership can only be handed off for a task created by the caller.'
      using errcode = '42501';
  end if;

  select p.owner_uid
    into v_owner_uid
    from public.projects p
   where p.id = p_project_id;

  if not found then
    raise exception 'Project not found.' using errcode = 'P0002';
  end if;

  if p_assignee_uid <> v_owner_uid
     and not exists (
       select 1
         from public.project_members pm
        where pm.project_id = p_project_id
          and pm.employee_uid = p_assignee_uid
     ) then
    insert into public.project_members (project_id, employee_uid, added_by_uid)
    values (p_project_id, p_assignee_uid, v_uid)
    on conflict (project_id, employee_uid) do nothing;
  end if;
end;
$function$;

revoke all on function private.lock_codex_project_for_task_creation(uuid)
  from public, anon;
revoke all on function private.add_codex_task_assignee_to_project(uuid, uuid, text)
  from public, anon;
grant execute on function private.lock_codex_project_for_task_creation(uuid)
  to authenticated;
grant execute on function private.add_codex_task_assignee_to_project(uuid, uuid, text)
  to authenticated;

create or replace function public.create_codex_project_task_atomically(
  p_project_id uuid,
  p_task jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_project_owner_uid text;
  v_assignee_uid text;
  v_task_id uuid;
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

  v_project_owner_uid := private.lock_codex_project_for_task_creation(p_project_id);
  v_assignee_uid := coalesce(nullif(pg_catalog.btrim(p_task->>'assigned_to_uid'), ''), v_uid);

  if v_assignee_uid <> v_uid
     and not private.has_codex_permission('tasks.manage_team') then
    raise exception 'Assigning tasks to another employee requires tasks.manage_team.'
      using errcode = '42501';
  end if;

  if nullif(pg_catalog.btrim(p_task->>'title'), '') is null then
    raise exception 'Task title is required.' using errcode = '22023';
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

  -- Add the assignee only after the task exists, allowing the private helper
  -- to prove the exact project, assignee, and creator relationship.
  if v_assignee_uid <> v_project_owner_uid
     and private.has_codex_permission('tasks.manage_team') then
    perform private.add_codex_task_assignee_to_project(
      p_project_id,
      v_task_id,
      v_assignee_uid
    );
  elsif v_assignee_uid <> v_project_owner_uid
        and private.has_codex_permission('projects.manage') then
    insert into public.project_members (project_id, employee_uid, added_by_uid)
    values (p_project_id, v_assignee_uid, v_uid)
    on conflict (project_id, employee_uid) do nothing;
  end if;

  return v_task_id;
end;
$function$;

revoke all on function public.create_codex_project_task_atomically(uuid, jsonb)
  from public, anon;
grant execute on function public.create_codex_project_task_atomically(uuid, jsonb)
  to authenticated;

comment on function public.create_codex_project_task_atomically(uuid, jsonb) is
  'Creates a project task as invoker and performs a narrowly validated assignee membership handoff for team task managers.';
