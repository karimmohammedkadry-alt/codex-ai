-- Harden the legacy AI action-log execution path.
-- This is source-only until a separately approved Production migration is applied.

begin;

create or replace function private.is_valid_legacy_ai_actions(p_actions jsonb)
returns boolean
language plpgsql
immutable
security invoker
set search_path = ''
as $function$
declare
  v_action jsonb;
  v_type text;
begin
  if pg_catalog.jsonb_typeof(p_actions) is distinct from 'array'
     or pg_catalog.jsonb_array_length(p_actions) > 5 then
    return false;
  end if;

  for v_action in
    select value from pg_catalog.jsonb_array_elements(p_actions)
  loop
    if pg_catalog.jsonb_typeof(v_action) is distinct from 'object'
       or pg_catalog.jsonb_typeof(v_action->'type') is distinct from 'string' then
      return false;
    end if;

    v_type := v_action->>'type';

    if v_type = 'create_task' then
      -- Assignment is deliberately not part of the legacy AI proposal schema.
      -- Tasks created by this path are always assigned to the requesting actor.
      if (v_action - array['type','title','description','priority','due_at']::text[])
           <> '{}'::jsonb
         or pg_catalog.jsonb_typeof(v_action->'title') is distinct from 'string'
         or pg_catalog.length(pg_catalog.btrim(v_action->>'title')) not between 2 and 180
         or (v_action ? 'description' and (
           pg_catalog.jsonb_typeof(v_action->'description') is distinct from 'string'
           or pg_catalog.length(v_action->>'description') > 1000
         ))
         or (v_action ? 'priority' and (
           pg_catalog.jsonb_typeof(v_action->'priority') is distinct from 'string'
           or v_action->>'priority' not in ('low','medium','high','urgent')
         ))
         or (v_action ? 'due_at' and (
           pg_catalog.jsonb_typeof(v_action->'due_at') is distinct from 'string'
           or pg_catalog.length(v_action->>'due_at') > 64
           or not pg_catalog.pg_input_is_valid(v_action->>'due_at', 'timestamp with time zone')
         )) then
        return false;
      end if;

    elsif v_type = 'notify_owner' then
      if (v_action - array['type','title','body']::text[]) <> '{}'::jsonb
         or (v_action ? 'title' and (
           pg_catalog.jsonb_typeof(v_action->'title') is distinct from 'string'
           or pg_catalog.length(v_action->>'title') > 160
         ))
         or (v_action ? 'body' and (
           pg_catalog.jsonb_typeof(v_action->'body') is distinct from 'string'
           or pg_catalog.length(v_action->>'body') > 1000
         )) then
        return false;
      end if;
    else
      return false;
    end if;
  end loop;

  return true;
end;
$function$;

revoke all on function private.is_valid_legacy_ai_actions(jsonb) from public, anon;
grant execute on function private.is_valid_legacy_ai_actions(jsonb) to authenticated;

-- Validate every proposed action at the database boundary, not only in the
-- Edge Function response normalizer (which a direct client can bypass).
alter policy ai_action_logs_insert
on public.ai_action_logs
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('ai.view')
  and requested_by_uid = private.current_firebase_uid()
  and private.is_valid_legacy_ai_actions(proposed_actions)
  and case
    when pg_catalog.jsonb_typeof(proposed_actions) = 'array' then
      (
        (
          approval_status = 'pending'
          and pg_catalog.jsonb_array_length(proposed_actions) between 1 and 5
        )
        or (
          approval_status = 'approved'
          and pg_catalog.jsonb_array_length(proposed_actions) = 0
        )
      )
    else false
  end
  and reviewed_by_uid is null
  and reviewed_at is null
  and executed_at is null
  and execution_result is null
);

create or replace function public.execute_codex_ai_actions(p_log_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  log_row public.ai_action_logs%rowtype;
  action jsonb;
  action_type text;
  actor_uid text;
  task_id uuid;
  result jsonb := pg_catalog.jsonb_build_object('actions', '[]'::jsonb);
begin
  actor_uid := private.current_firebase_uid();

  if actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.view')
     or not private.has_codex_permission('ai.manage') then
    raise exception 'Insufficient permissions to execute AI actions'
      using errcode = '42501';
  end if;

  if p_log_id is null then
    raise exception 'AI action log ID is required'
      using errcode = '22023';
  end if;

  select *
    into log_row
    from public.ai_action_logs
   where id = p_log_id
   for update;

  if not found then
    raise exception 'AI action log not found';
  end if;

  if log_row.approval_status <> 'approved'
     or log_row.reviewed_by_uid is null
     or log_row.reviewed_at is null then
    raise exception 'AI actions must be reviewed and approved before execution';
  end if;

  if private.is_valid_legacy_ai_actions(log_row.proposed_actions) is distinct from true then
    raise exception 'Invalid AI action payload';
  end if;

  for action in
    select value
      from pg_catalog.jsonb_array_elements(log_row.proposed_actions)
  loop
    action_type := action->>'type';

    if action_type = 'create_task' then
      if not private.has_codex_permission('tasks.manage') then
        raise exception 'Task management permission is required for AI task creation'
          using errcode = '42501';
      end if;

      insert into public.tasks (
        title, description, status, priority,
        assigned_to_uid, created_by_uid, due_at
      )
      values (
        pg_catalog.btrim(action->>'title'),
        coalesce(action->>'description', ''),
        'todo',
        coalesce(action->>'priority', 'medium'),
        actor_uid,
        actor_uid,
        nullif(action->>'due_at', '')::timestamptz
      )
      returning id into task_id;

      result := pg_catalog.jsonb_set(
        result,
        '{actions}',
        (result->'actions') || pg_catalog.jsonb_build_array(
          pg_catalog.jsonb_build_object(
            'type', 'create_task',
            'task_id', task_id,
            'status', 'succeeded'
          )
        )
      );

    elsif action_type = 'notify_owner' then
      insert into public.notifications (recipient_uid, title, body, category)
      select
        u.firebase_uid,
        pg_catalog.left(
          coalesce(nullif(action->>'title', ''), 'اقتراح من مساعد CODEX'),
          160
        ),
        pg_catalog.left(
          coalesce(nullif(action->>'body', ''), 'يوجد إجراء مقترح من مساعد CODEX.'),
          1000
        ),
        'ai'
      from public.app_users as u
      where u.is_active = true
        and u.role = 'owner';

      result := pg_catalog.jsonb_set(
        result,
        '{actions}',
        (result->'actions') || pg_catalog.jsonb_build_array(
          pg_catalog.jsonb_build_object(
            'type', 'notify_owner',
            'status', 'succeeded'
          )
        )
      );
    end if;
  end loop;

  update public.ai_action_logs
     set approval_status = 'executed',
         executed_at = pg_catalog.now(),
         execution_result = result
   where id = p_log_id;

  -- Preserve reviewed_by_uid and reviewed_at: execution is not a new review.
  return result;
end;
$function$;

revoke all on function public.execute_codex_ai_actions(uuid) from public, anon;
grant execute on function public.execute_codex_ai_actions(uuid) to authenticated;

do $verification$
begin
  if not exists (
    select 1
      from pg_catalog.pg_policies
     where schemaname = 'public'
       and tablename = 'ai_action_logs'
       and policyname = 'ai_action_logs_insert'
       and with_check like '%is_valid_legacy_ai_actions%'
  ) then
    raise exception 'AI action insert policy is missing strict payload validation';
  end if;

  if not exists (
    select 1
      from pg_catalog.pg_proc p
      join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname = 'execute_codex_ai_actions'
       and pg_catalog.pg_get_functiondef(p.oid) like '%tasks.manage%'
  ) then
    raise exception 'Legacy AI task execution is missing tasks.manage enforcement';
  end if;
end;
$verification$;

commit;
