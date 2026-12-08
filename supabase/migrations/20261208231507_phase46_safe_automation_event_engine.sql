alter table public.automation_rules drop constraint if exists automation_rules_trigger_event_check;
alter table public.automation_rules add constraint automation_rules_trigger_event_check check (trigger_event in ('clients.created','projects.created','tasks.created','tasks.completed','payments.received','contracts.activated'));
alter table public.automation_rules drop constraint if exists automation_rules_conditions_object_check;
alter table public.automation_rules add constraint automation_rules_conditions_object_check check (jsonb_typeof(conditions)='object');

create or replace function public.validate_codex_automation_rule()
returns trigger language plpgsql set search_path=public as $$
declare action jsonb; action_type text;
begin
 if jsonb_typeof(new.actions)<>'array' or jsonb_array_length(new.actions)=0 then raise exception 'Automation rule must contain at least one action'; end if;
 if jsonb_array_length(new.actions)>10 then raise exception 'Automation rule cannot contain more than 10 actions'; end if;
 for action in select value from jsonb_array_elements(new.actions) loop
  if jsonb_typeof(action)<>'object' then raise exception 'Automation actions must be objects'; end if;
  action_type:=action->>'type';
  if action_type not in ('notify_owner','notify_user','create_task') then raise exception 'Unsupported automation action type: %',coalesce(action_type,'null'); end if;
  if action_type='create_task' and length(btrim(coalesce(action->>'title','')))<2 then raise exception 'create_task action requires a title of at least 2 characters'; end if;
 end loop;
 return new;
end; $$;
drop trigger if exists automation_rules_validate on public.automation_rules;
create trigger automation_rules_validate before insert or update of actions,trigger_event,conditions on public.automation_rules for each row execute function public.validate_codex_automation_rule();

create or replace function public.process_codex_automation_event(p_event text,p_payload jsonb,p_actor_uid text)
returns void language plpgsql security definer set search_path=public as $$
declare rule_row public.automation_rules%rowtype; run_id uuid; action jsonb; action_type text; v_result jsonb; v_created_task uuid; v_target_uid text; v_title text; v_body text;
begin
 if p_event not in ('clients.created','projects.created','tasks.created','tasks.completed','payments.received','contracts.activated') then return; end if;
 for rule_row in
  select * from public.automation_rules r
  where r.is_active and r.trigger_event=p_event
   and not exists(select 1 from jsonb_each(r.conditions) c where coalesce(p_payload->c.key,'null'::jsonb)<>c.value)
  order by r.created_at
 loop
  insert into public.automation_runs(rule_id,trigger_event,event_payload,status,started_at)
  values(rule_row.id,p_event,coalesce(p_payload,'{}'::jsonb),'running',now()) returning id into run_id;
  v_result:=jsonb_build_object('actions',jsonb_build_array());
  begin
   for action in select value from jsonb_array_elements(rule_row.actions) loop
    action_type:=action->>'type';
    if action_type='notify_owner' then
     v_title:=coalesce(nullif(action->>'title',''),'تنبيه أتمتة CODEX');
     v_body:=coalesce(nullif(action->>'body',''),'حدث: '||p_event);
     insert into public.notifications(recipient_uid,title,body,category,related_entity_type,related_entity_id)
     select u.firebase_uid,v_title,v_body,'automation',p_event,nullif(p_payload->>'id','')::uuid from public.app_users u where u.is_active and u.role='owner';
     v_result:=jsonb_set(v_result,'{actions}',(v_result->'actions')||jsonb_build_array(jsonb_build_object('type',action_type,'status','succeeded')));
    elsif action_type='notify_user' then
     v_target_uid:=coalesce(nullif(action->>'user_uid',''),nullif(p_payload->>'assigned_to_uid',''),p_actor_uid);
     if v_target_uid is null or not exists(select 1 from public.app_users u where u.firebase_uid=v_target_uid and u.is_active) then raise exception 'notify_user target is missing or inactive'; end if;
     insert into public.notifications(recipient_uid,title,body,category,related_entity_type,related_entity_id)
     values(v_target_uid,coalesce(nullif(action->>'title',''),'تنبيه CODEX'),coalesce(nullif(action->>'body',''),'حدث: '||p_event),'automation',p_event,nullif(p_payload->>'id','')::uuid);
     v_result:=jsonb_set(v_result,'{actions}',(v_result->'actions')||jsonb_build_array(jsonb_build_object('type',action_type,'status','succeeded')));
    elsif action_type='create_task' then
     v_target_uid:=coalesce(nullif(action->>'assigned_to_uid',''),p_actor_uid,rule_row.created_by_uid);
     if not exists(select 1 from public.app_users u where u.firebase_uid=v_target_uid and u.is_active) then raise exception 'create_task assignee is missing or inactive'; end if;
     insert into public.tasks(title,description,status,priority,assigned_to_uid,created_by_uid,project_id,client_id,due_at)
     values(btrim(action->>'title'),nullif(action->>'description',''),'todo',case when action->>'priority' in ('low','medium','high','urgent') then action->>'priority' else 'medium' end,v_target_uid,coalesce(p_actor_uid,rule_row.created_by_uid),nullif(action->>'project_id','')::uuid,nullif(action->>'client_id','')::uuid,nullif(action->>'due_at','')::timestamptz)
     returning id into v_created_task;
     v_result:=jsonb_set(v_result,'{actions}',(v_result->'actions')||jsonb_build_array(jsonb_build_object('type',action_type,'status','succeeded','task_id',v_created_task)));
    end if;
   end loop;
   update public.automation_runs set status='succeeded',result=v_result,completed_at=now() where id=run_id;
  exception when others then
   update public.automation_runs set status='failed',error_message=left(sqlerrm,1000),result=v_result,completed_at=now() where id=run_id;
  end;
 end loop;
end; $$;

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
drop trigger if exists codex_automation_clients on public.clients;
create trigger codex_automation_clients after insert on public.clients for each row execute function public.capture_codex_automation_event();
drop trigger if exists codex_automation_projects on public.projects;
create trigger codex_automation_projects after insert on public.projects for each row execute function public.capture_codex_automation_event();
drop trigger if exists codex_automation_tasks on public.tasks;
create trigger codex_automation_tasks after insert or update of status on public.tasks for each row execute function public.capture_codex_automation_event();
drop trigger if exists codex_automation_payments on public.client_payments;
create trigger codex_automation_payments after update of status on public.client_payments for each row execute function public.capture_codex_automation_event();
drop trigger if exists codex_automation_contracts on public.client_contracts;
create trigger codex_automation_contracts after update of status on public.client_contracts for each row execute function public.capture_codex_automation_event();
