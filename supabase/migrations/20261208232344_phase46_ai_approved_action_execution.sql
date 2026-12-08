create or replace function public.execute_codex_ai_actions(p_log_id uuid)
returns jsonb language plpgsql security invoker set search_path=public as $$
declare log_row public.ai_action_logs%rowtype; action jsonb; action_type text; actor_uid text; target_uid text; task_id uuid; result jsonb:=jsonb_build_object('actions',jsonb_build_array());
begin
 actor_uid:=public.current_firebase_uid();
 if actor_uid is null or not public.is_active_codex_user() or not public.has_codex_permission('ai.manage') then raise exception 'Insufficient permissions to execute AI actions'; end if;
 select * into log_row from public.ai_action_logs where id=p_log_id for update;
 if not found then raise exception 'AI action log not found'; end if;
 if log_row.approval_status<>'approved' then raise exception 'AI actions must be approved before execution'; end if;
 if jsonb_typeof(log_row.proposed_actions)<>'array' or jsonb_array_length(log_row.proposed_actions)>5 then raise exception 'Invalid AI action list'; end if;
 for action in select value from jsonb_array_elements(log_row.proposed_actions) loop
  action_type:=action->>'type';
  if action_type='create_task' then
   if length(btrim(coalesce(action->>'title','')))<2 then raise exception 'AI task title is invalid'; end if;
   target_uid:=coalesce(nullif(action->>'assigned_to_uid',''),actor_uid);
   if not exists(select 1 from public.app_users u where u.firebase_uid=target_uid and u.is_active) then target_uid:=actor_uid; end if;
   insert into public.tasks(title,description,status,priority,assigned_to_uid,created_by_uid,due_at)
   values(left(btrim(action->>'title'),180),left(coalesce(action->>'description',''),1000),'todo',case when action->>'priority' in ('low','medium','high','urgent') then action->>'priority' else 'medium' end,target_uid,actor_uid,nullif(action->>'due_at','')::timestamptz)
   returning id into task_id;
   result:=jsonb_set(result,'{actions}',(result->'actions')||jsonb_build_array(jsonb_build_object('type','create_task','task_id',task_id,'status','succeeded')));
  elsif action_type='notify_owner' then
   insert into public.notifications(recipient_uid,title,body,category)
   select u.firebase_uid,left(coalesce(nullif(action->>'title',''),'اقتراح من مساعد CODEX'),160),left(coalesce(nullif(action->>'body',''),'يوجد إجراء مقترح من مساعد CODEX.'),1000),'ai'
   from public.app_users u where u.is_active and u.role='owner';
   result:=jsonb_set(result,'{actions}',(result->'actions')||jsonb_build_array(jsonb_build_object('type','notify_owner','status','succeeded')));
  else raise exception 'Unsupported AI action type: %',coalesce(action_type,'null');
  end if;
 end loop;
 update public.ai_action_logs set approval_status='executed',reviewed_by_uid=actor_uid,reviewed_at=coalesce(reviewed_at,now()),executed_at=now(),execution_result=result where id=p_log_id;
 return result;
end; $$;
grant execute on function public.execute_codex_ai_actions(uuid) to authenticated;
drop trigger if exists codex_audit_ai_action_logs on public.ai_action_logs;
create trigger codex_audit_ai_action_logs after insert or update or delete on public.ai_action_logs for each row execute function public.capture_codex_audit_log();
