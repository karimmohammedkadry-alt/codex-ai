-- Keep the database rule validator aligned with the UI and durable queue worker.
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

  return new;
end;
$function$;
