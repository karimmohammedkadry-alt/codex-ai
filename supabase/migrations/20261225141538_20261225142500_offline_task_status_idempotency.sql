begin;

create table if not exists private.codex_offline_task_operations (
  operation_id uuid primary key,
  actor_uid text not null,
  task_id uuid not null,
  expected_updated_at timestamptz not null,
  requested_status text not null
    check (requested_status in ('todo', 'in_progress', 'blocked', 'done', 'cancelled')),
  outcome text not null default 'processing'
    check (outcome in ('processing', 'applied', 'conflict')),
  result_updated_at timestamptz,
  observed_updated_at timestamptz,
  created_at timestamptz not null default pg_catalog.now()
);

create index if not exists codex_offline_task_operations_created_at_idx
  on private.codex_offline_task_operations (created_at);

revoke all on table private.codex_offline_task_operations from public, anon, authenticated;

comment on table private.codex_offline_task_operations is
  'Private idempotency ledger for explicitly allowlisted offline task-status operations. Never exposed directly through the Data API.';

create or replace function public.apply_codex_offline_task_status(
  p_operation_id uuid,
  p_task_id uuid,
  p_expected_updated_at timestamptz,
  p_new_status text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_task public.tasks%rowtype;
  v_existing private.codex_offline_task_operations%rowtype;
  v_reserved uuid;
  v_result_updated_at timestamptz;
begin
  if auth.uid() is null
     or v_actor_uid is null
     or not private.is_active_codex_account() then
    raise exception 'An active authenticated CODEX account is required'
      using errcode = '42501';
  end if;

  if not private.has_codex_permission('tasks.manage') then
    raise exception 'Task update permission is required'
      using errcode = '42501';
  end if;

  if p_operation_id is null
     or p_task_id is null
     or p_expected_updated_at is null
     or p_new_status not in ('todo', 'in_progress', 'blocked', 'done', 'cancelled') then
    raise exception 'A valid operation id, task id, base version, and task status are required'
      using errcode = '22023';
  end if;

  select * into v_existing
    from private.codex_offline_task_operations
   where operation_id = p_operation_id
   for update;

  if found then
    if v_existing.actor_uid <> v_actor_uid
       or v_existing.task_id <> p_task_id
       or v_existing.expected_updated_at <> p_expected_updated_at
       or v_existing.requested_status <> p_new_status then
      raise exception 'The idempotency key has already been used for a different operation'
        using errcode = '23505';
    end if;

    return pg_catalog.jsonb_build_object(
      'outcome', v_existing.outcome,
      'updated_at', v_existing.result_updated_at,
      'current_updated_at', v_existing.observed_updated_at
    );
  end if;

  select * into v_task
    from public.tasks
   where id = p_task_id
   for update;

  if not found then
    raise exception 'Task not found or not available to this account'
      using errcode = 'P0002';
  end if;

  if not private.has_codex_permission('tasks.manage_team')
     and v_task.assigned_to_uid is distinct from v_actor_uid then
    raise exception 'This task is not assigned to the current account'
      using errcode = '42501';
  end if;

  insert into private.codex_offline_task_operations (
    operation_id, actor_uid, task_id, expected_updated_at, requested_status
  ) values (
    p_operation_id, v_actor_uid, p_task_id, p_expected_updated_at, p_new_status
  )
  on conflict (operation_id) do nothing
  returning operation_id into v_reserved;

  if v_reserved is null then
    select * into v_existing
      from private.codex_offline_task_operations
     where operation_id = p_operation_id
     for update;

    if v_existing.actor_uid <> v_actor_uid
       or v_existing.task_id <> p_task_id
       or v_existing.expected_updated_at <> p_expected_updated_at
       or v_existing.requested_status <> p_new_status then
      raise exception 'The idempotency key has already been used for a different operation'
        using errcode = '23505';
    end if;

    return pg_catalog.jsonb_build_object(
      'outcome', v_existing.outcome,
      'updated_at', v_existing.result_updated_at,
      'current_updated_at', v_existing.observed_updated_at
    );
  end if;

  if v_task.updated_at is distinct from p_expected_updated_at then
    update private.codex_offline_task_operations
       set outcome = 'conflict',
           observed_updated_at = v_task.updated_at
     where operation_id = p_operation_id;

    return pg_catalog.jsonb_build_object(
      'outcome', 'conflict',
      'current_updated_at', v_task.updated_at
    );
  end if;

  update public.tasks
     set status = p_new_status,
         completed_at = case
           when p_new_status = 'done'
             then coalesce(completed_at, pg_catalog.clock_timestamp())
           else null
         end
   where id = p_task_id
   returning updated_at into v_result_updated_at;

  update private.codex_offline_task_operations
     set outcome = 'applied',
         result_updated_at = v_result_updated_at
   where operation_id = p_operation_id;

  return pg_catalog.jsonb_build_object(
    'outcome', 'applied',
    'updated_at', v_result_updated_at
  );
end;
$function$;

revoke all on function public.apply_codex_offline_task_status(uuid, uuid, timestamptz, text)
  from public, anon;
grant execute on function public.apply_codex_offline_task_status(uuid, uuid, timestamptz, text)
  to authenticated;

commit;