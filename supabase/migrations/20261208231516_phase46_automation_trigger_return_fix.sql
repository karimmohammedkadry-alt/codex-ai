create or replace function public.capture_codex_automation_event()
returns trigger language plpgsql security definer set search_path=public as $$
declare event_name text; payload jsonb; actor text;
begin
 if pg_trigger_depth()>1 then return new; end if;
 if tg_table_name='clients' and tg_op='INSERT' then event_name:='clients.created';
 elsif tg_table_name='projects' and tg_op='INSERT' then event_name:='projects.created';
 elsif tg_table_name='tasks' and tg_op='INSERT' then event_name:='tasks.created';
 elsif tg_table_name='tasks' and tg_op='UPDATE' and old.status is distinct from new.status and new.status='done' then event_name:='tasks.completed';
 elsif tg_table_name='client_payments' and tg_op='UPDATE' and old.status is distinct from new.status and new.status='paid' then event_name:='payments.received';
 elsif tg_table_name='client_contracts' and tg_op='UPDATE' and old.status is distinct from new.status and new.status='active' then event_name:='contracts.activated';
 else return new; end if;
 payload:=to_jsonb(new);
 actor:=coalesce(public.current_firebase_uid(),payload->>'created_by_uid',payload->>'owner_uid');
 perform public.process_codex_automation_event(event_name,payload,actor);
 return new;
end; $$;