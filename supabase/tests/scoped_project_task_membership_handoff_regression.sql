-- Static catalog regression for the scoped project-task membership handoff.
-- Run in an approved database after migration 20261225160000.

do $$
declare
  v_rpc oid;
  v_lock oid;
  v_handoff oid;
  v_definition text;
begin
  select p.oid into v_rpc
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public'
     and p.proname = 'create_codex_project_task_atomically'
     and pg_catalog.pg_get_function_identity_arguments(p.oid) = 'p_project_id uuid, p_task jsonb';

  select p.oid into v_lock
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'private'
     and p.proname = 'lock_codex_project_for_task_creation'
     and pg_catalog.pg_get_function_identity_arguments(p.oid) = 'p_project_id uuid';

  select p.oid into v_handoff
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'private'
     and p.proname = 'add_codex_task_assignee_to_project'
     and pg_catalog.pg_get_function_identity_arguments(p.oid) = 'p_project_id uuid, p_task_id uuid, p_assignee_uid text';

  if v_rpc is null or v_lock is null or v_handoff is null then
    raise exception 'Scoped project-task helper or RPC is missing';
  end if;

  if (select p.prosecdef from pg_catalog.pg_proc p where p.oid = v_rpc) then
    raise exception 'Public task-creation RPC must remain SECURITY INVOKER';
  end if;

  if not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = v_lock)
     or not (select p.prosecdef from pg_catalog.pg_proc p where p.oid = v_handoff) then
    raise exception 'Private project-task helpers must be SECURITY DEFINER';
  end if;

  if not has_function_privilege('authenticated', v_lock, 'EXECUTE')
     or not has_function_privilege('authenticated', v_handoff, 'EXECUTE')
     or has_function_privilege('anon', v_lock, 'EXECUTE')
     or has_function_privilege('anon', v_handoff, 'EXECUTE') then
    raise exception 'Private helper execution grants are not scoped correctly';
  end if;

  v_definition := pg_catalog.pg_get_functiondef(v_rpc);
  if pg_catalog.position('private.lock_codex_project_for_task_creation' in v_definition) = 0
     or pg_catalog.position('private.add_codex_task_assignee_to_project' in v_definition) = 0 then
    raise exception 'Public task RPC does not use both scoped helper functions';
  end if;

  if pg_catalog.position('insert into public.tasks' in v_definition)
       > pg_catalog.position('private.add_codex_task_assignee_to_project' in v_definition) then
    raise exception 'Assignee membership handoff must occur after task creation';
  end if;
end;
$$;
