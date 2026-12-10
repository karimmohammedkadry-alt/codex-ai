drop trigger if exists codex_automation_clients_created on public.clients;
drop trigger if exists codex_automation_projects_created on public.projects;
drop trigger if exists codex_automation_tasks_events on public.tasks;
drop trigger if exists codex_automation_payments_received on public.client_payments;
drop trigger if exists codex_automation_contracts_activated on public.client_contracts;
drop function if exists codex_private.enqueue_automation_event();

create or replace function public.process_codex_automation_event(p_event text,p_payload jsonb,p_actor_uid text)
returns void language plpgsql security definer set search_path=public
as $function$
declare
 rule_row public.automation_rules%rowtype;
 run_id uuid;
 action jsonb;
 action_type text;
 v_result jsonb;
 v_created_task uuid;
 v_target_uid text;
 v_title text;
 v_body text;
 v_action_count integer;
begin
 if p_event not in ('clients.created','projects.created','tasks.created','tasks.completed','payments.received','contracts.activated') then return; end if;
 for rule_row in
  select * from public.automation_rules r
  where r.is_active and r.trigger_event=p_event
    and not exists (select 1 from jsonb_each(r.conditions) c where coalesce(p_payload->c.key,'null'::jsonb)<>c.value)
  order by r.created_at
 loop
  insert into public.automation_runs(rule_id,trigger_event,event_payload,status,started_at)
  values(rule_row.id,p_event,coalesce(p_payload,'{}'::jsonb),'running',now()) returning id into run_id;
  v_result:=jsonb_build_object('actions',jsonb_build_array());
  begin
   if jsonb_typeof(rule_row.actions)<>'array' then raise exception 'Automation actions must be a JSON array'; end if;
   select jsonb_array_length(rule_row.actions) into v_action_count;
   if v_action_count<1 or v_action_count>5 then raise exception 'Automation rule must contain between 1 and 5 actions'; end if;
   for action in select value from jsonb_array_elements(rule_row.actions)
   loop
    action_type:=action->>'type';
    if action_type='notify_owner' then
     v_title:=coalesce(nullif(action->>'title',''),'تنبيه أتمتة CODEX');
     v_body:=coalesce(nullif(action->>'body',''),'حدث: '||p_event);
     insert into public.notifications(recipient_uid,title,body,category,related_entity_type,related_entity_id)
     select u.firebase_uid,v_title,v_body,'automation',coalesce(p_payload->>'entity_type',p_event),
       nullif(coalesce(p_payload->>'entity_id',p_payload->>'id'),'')::uuid
     from public.app_users u where u.is_active and u.role='owner';
     v_result:=jsonb_set(v_result,'{actions}',(v_result->'actions')||jsonb_build_array(jsonb_build_object('type',action_type,'status','succeeded')));
    elsif action_type='notify_user' then
     v_target_uid:=coalesce(nullif(action->>'user_uid',''),nullif(p_payload->>'assigned_to_uid',''),p_actor_uid);
     if v_target_uid is null or not exists(select 1 from public.app_users u where u.firebase_uid=v_target_uid and u.is_active) then raise exception 'notify_user target is missing or inactive'; end if;
     insert into public.notifications(recipient_uid,title,body,category,related_entity_type,related_entity_id)
     values(v_target_uid,coalesce(nullif(action->>'title',''),'تنبيه CODEX'),coalesce(nullif(action->>'body',''),'حدث: '||p_event),
       'automation',coalesce(p_payload->>'entity_type',p_event),nullif(coalesce(p_payload->>'entity_id',p_payload->>'id'),'')::uuid);
     v_result:=jsonb_set(v_result,'{actions}',(v_result->'actions')||jsonb_build_array(jsonb_build_object('type',action_type,'status','succeeded')));
    elsif action_type='create_task' then
     if length(btrim(coalesce(action->>'title','')))=0 then raise exception 'create_task action requires a title'; end if;
     v_target_uid:=coalesce(nullif(action->>'assigned_to_uid',''),p_actor_uid,rule_row.created_by_uid);
     if not exists(select 1 from public.app_users u where u.firebase_uid=v_target_uid and u.is_active) then raise exception 'create_task assignee is missing or inactive'; end if;
     insert into public.tasks(title,description,status,priority,assigned_to_uid,created_by_uid,project_id,client_id,due_at,automation_generated,automation_run_id)
     values(btrim(action->>'title'),nullif(action->>'description',''),'todo',
       case when action->>'priority' in ('low','medium','high','urgent') then action->>'priority' else 'medium' end,
       v_target_uid,coalesce(p_actor_uid,rule_row.created_by_uid),
       coalesce(nullif(action->>'project_id','')::uuid,nullif(p_payload->>'project_id','')::uuid),
       coalesce(nullif(action->>'client_id','')::uuid,nullif(p_payload->>'client_id','')::uuid),
       nullif(action->>'due_at','')::timestamptz,true,run_id) returning id into v_created_task;
     v_result:=jsonb_set(v_result,'{actions}',(v_result->'actions')||jsonb_build_array(jsonb_build_object('type',action_type,'status','succeeded','task_id',v_created_task)));
    else
     raise exception 'Unsupported automation action type: %',coalesce(action_type,'(missing)');
    end if;
   end loop;
   update public.automation_runs set status='succeeded',result=v_result,completed_at=now() where id=run_id;
  exception when others then
   update public.automation_runs set status='failed',error_message=left(sqlerrm,1000),result=v_result,completed_at=now() where id=run_id;
  end;
 end loop;
end;
$function$;

revoke all on function public.process_codex_automation_event(text,jsonb,text) from public,anon,authenticated;
revoke all on function public.capture_codex_automation_event() from public,anon,authenticated;
