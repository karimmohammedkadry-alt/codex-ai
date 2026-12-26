-- Restrict automation rule conditions to fields actually emitted by each event.
-- The UI uses the same field catalog. Existing rules are left untouched unless
-- their conditions or trigger event are edited; unrelated updates remain possible.
create or replace function public.validate_codex_automation_rule()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
  v_action jsonb;
  v_action_type text;
  v_action_count integer;
  v_title text;
  v_allowed_keys text[];
  v_condition record;
  v_expected_type text;
  v_actual_type text;
begin
  if pg_catalog.jsonb_typeof(new.actions) is distinct from 'array' then
    raise exception 'Automation actions must be a JSON array'
      using errcode = '22023';
  end if;

  v_action_count := pg_catalog.jsonb_array_length(new.actions);
  if v_action_count < 1 or v_action_count > 5 then
    raise exception 'Automation rule must contain between 1 and 5 actions'
      using errcode = '22023';
  end if;

  if pg_catalog.jsonb_typeof(new.conditions) is distinct from 'object' then
    raise exception 'Automation conditions must be a JSON object'
      using errcode = '22023';
  end if;

  for v_action in
    select value from pg_catalog.jsonb_array_elements(new.actions)
  loop
    if pg_catalog.jsonb_typeof(v_action) is distinct from 'object' then
      raise exception 'Automation actions must be JSON objects'
        using errcode = '22023';
    end if;

    v_action_type := v_action->>'type';
    if v_action_type is null
       or v_action_type not in ('notify_owner', 'notify_user', 'create_task') then
      raise exception 'Unsupported automation action type: %',
        coalesce(v_action_type, '(missing)')
        using errcode = '22023';
    end if;

    if v_action_type = 'create_task' then
      v_title := pg_catalog.btrim(coalesce(v_action->>'title', ''));
      if pg_catalog.char_length(v_title) < 2
         or pg_catalog.char_length(v_title) > 180 then
        raise exception 'create_task title must contain 2–180 characters'
          using errcode = '22023';
      end if;

      if pg_catalog.char_length(coalesce(v_action->>'description', '')) > 1000 then
        raise exception 'create_task description cannot exceed 1000 characters'
          using errcode = '22023';
      end if;

      if v_action ? 'priority'
         and coalesce(v_action->>'priority', '') not in ('low', 'medium', 'high', 'urgent') then
        raise exception 'Unsupported create_task priority'
          using errcode = '22023';
      end if;
    end if;
  end loop;

  if tg_op = 'INSERT'
     or new.conditions is distinct from old.conditions
     or new.trigger_event is distinct from old.trigger_event then
    v_allowed_keys := case new.trigger_event
      when 'clients.created' then array[
        'id', 'entity_type', 'entity_id', 'actor_uid', 'client_id', 'source'
      ]
      when 'projects.created' then array[
        'id', 'entity_type', 'entity_id', 'actor_uid', 'project_id'
      ]
      when 'tasks.created' then array[
        'id', 'entity_type', 'entity_id', 'actor_uid', 'task_id',
        'project_id', 'client_id', 'status', 'priority', 'assigned_to_uid', 'due_at'
      ]
      when 'tasks.completed' then array[
        'id', 'entity_type', 'entity_id', 'actor_uid', 'task_id',
        'project_id', 'client_id', 'status', 'priority', 'assigned_to_uid', 'due_at'
      ]
      when 'payments.received' then array[
        'id', 'entity_type', 'entity_id', 'actor_uid', 'client_id',
        'project_id', 'amount', 'currency', 'status'
      ]
      when 'contracts.activated' then array[
        'id', 'entity_type', 'entity_id', 'actor_uid', 'client_id',
        'project_id', 'contract_number'
      ]
      else null
    end;

    if v_allowed_keys is null then
      raise exception 'Unsupported automation trigger event: %', new.trigger_event
        using errcode = '22023';
    end if;

    for v_condition in
      select key, value from pg_catalog.jsonb_each(new.conditions)
    loop
      if not (v_condition.key = any(v_allowed_keys)) then
        raise exception 'Unsupported condition field "%" for event "%"',
          v_condition.key, new.trigger_event
          using errcode = '22023';
      end if;

      v_expected_type := case
        when v_condition.key = 'amount' then 'number'
        else 'string'
      end;
      v_actual_type := pg_catalog.jsonb_typeof(v_condition.value);
      if v_actual_type is distinct from v_expected_type then
        raise exception 'Condition field "%" for event "%" must be a JSON %',
          v_condition.key, new.trigger_event, v_expected_type
          using errcode = '22023';
      end if;
    end loop;
  end if;

  return new;
end;
$function$;
