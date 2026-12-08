create or replace function public.validate_codex_automation_rule()
returns trigger language plpgsql set search_path=public as $$
declare action jsonb; action_type text;
begin
 if jsonb_typeof(new.actions)<>'array' or jsonb_array_length(new.actions)=0 then raise exception 'Automation rule must contain at least one action'; end if;
 if jsonb_array_length(new.actions)>10 then raise exception 'Automation rule cannot contain more than 10 actions'; end if;
 for action in select value from jsonb_array_elements(new.actions) loop
  if jsonb_typeof(action)<>'object' then raise exception 'Automation actions must be objects'; end if;
  action_type:=action->>'type';
  if action_type is null or action_type not in ('notify_owner','notify_user','create_task') then raise exception 'Unsupported automation action type: %',coalesce(action_type,'null'); end if;
  if action_type='create_task' and length(btrim(coalesce(action->>'title','')))<2 then raise exception 'create_task action requires a title of at least 2 characters'; end if;
 end loop;
 return new;
end; $$;