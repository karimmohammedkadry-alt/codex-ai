-- Give each automation action its own notification category.
-- The existing unique index (recipient_uid, category, related_entity_id)
-- otherwise collides when separate automation events target the same entity.
-- This migration is additive to the application branch and must be reviewed
-- before any production migration is applied.

create or replace function codex_private.process_automation_queue(p_batch_size integer default 20)
returns integer
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'codex_private'
as $function$
declare
  v_run record;
  v_action jsonb;
  v_action_index integer;
  v_action_type text;
  v_target_uid text;
  v_task_id uuid;
  v_result jsonb;
  v_processed integer := 0;
  v_action_count integer;
  v_due_at timestamptz;
  v_project_id uuid;
  v_client_id uuid;
  v_notification_category text;
  v_created_by_uid text;
begin
  if p_batch_size is null or p_batch_size < 1 or p_batch_size > 100 then
    raise exception 'Automation batch size must be between 1 and 100' using errcode = '22023';
  end if;

  for v_run in
    select ar.id, ar.rule_id, ar.trigger_event, ar.event_payload,
           ar.actions_snapshot, ar.rule_created_by_uid, ar.attempt_count
    from public.automation_runs ar
    where ar.status = 'queued' and ar.next_attempt_at <= now()
      and ar.actions_snapshot is not null
    order by ar.next_attempt_at, ar.started_at, ar.id
    limit p_batch_size
    for update skip locked
  loop
    update public.automation_runs
       set status='running', attempt_count=v_run.attempt_count+1,
           started_at=now(), completed_at=null, error_message=null
     where id=v_run.id;

    begin
      if jsonb_typeof(v_run.actions_snapshot) <> 'array' then
        raise exception 'Automation actions snapshot must be a JSON array';
      end if;
      v_action_count := jsonb_array_length(v_run.actions_snapshot);
      if v_action_count < 1 or v_action_count > 5 then
        raise exception 'Automation rule must contain between 1 and 5 actions';
      end if;
      v_result := jsonb_build_object('actions',jsonb_build_array());

      for v_action, v_action_index in
        select action_entry.value, action_entry.ordinality::integer
        from jsonb_array_elements(v_run.actions_snapshot)
          with ordinality as action_entry(value, ordinality)
      loop
        if jsonb_typeof(v_action) <> 'object' then
          raise exception 'Automation action entries must be objects';
        end if;
        v_action_type := v_action->>'type';
        -- Keep the existing finance notification category unchanged; finance
        -- automation is outside this stage's scope.
        v_notification_category := case
          when v_run.trigger_event = 'payments.received' then 'automation'
          else 'automation:' || v_run.id::text || ':' || v_action_index::text
        end;

        if v_action_type = 'notify_owner' then
          insert into public.notifications
            (recipient_uid,title,body,category,related_entity_type,related_entity_id)
          select u.firebase_uid,
            coalesce(nullif(v_action->>'title',''),'تنبيه أتمتة CODEX'),
            coalesce(nullif(v_action->>'body',''),'حدث: '||v_run.trigger_event),
            v_notification_category,
            v_run.event_payload->>'entity_type',
            nullif(v_run.event_payload->>'entity_id','')::uuid
          from public.app_users u
          where u.is_active=true and u.deleted_at is null and u.role='owner';

          v_result := jsonb_set(v_result,'{actions}',(v_result->'actions')||
            jsonb_build_array(jsonb_build_object('type',v_action_type,'status','succeeded')));

        elsif v_action_type = 'notify_user' then
          v_target_uid := coalesce(nullif(v_action->>'user_uid',''),
            nullif(v_run.event_payload->>'assigned_to_uid',''),
            nullif(v_run.event_payload->>'actor_uid',''));
          if v_target_uid is null or not exists (
            select 1 from public.app_users u
            where u.firebase_uid=v_target_uid and u.is_active=true and u.deleted_at is null
          ) then
            raise exception 'notify_user target is missing or inactive';
          end if;

          insert into public.notifications
            (recipient_uid,title,body,category,related_entity_type,related_entity_id)
          values (
            v_target_uid,
            coalesce(nullif(v_action->>'title',''),'تنبيه CODEX'),
            coalesce(nullif(v_action->>'body',''),'حدث: '||v_run.trigger_event),
            v_notification_category,
            v_run.event_payload->>'entity_type',
            nullif(v_run.event_payload->>'entity_id','')::uuid
          );

          v_result := jsonb_set(v_result,'{actions}',(v_result->'actions')||
            jsonb_build_array(jsonb_build_object('type',v_action_type,'status','succeeded')));

        elsif v_action_type = 'create_task' then
          -- This worker bypasses table RLS by design. Only rules owned by an
          -- active Owner may perform privileged task creation.
          if v_run.rule_created_by_uid is null or not exists (
            select 1 from public.app_users u
            where u.firebase_uid = v_run.rule_created_by_uid
              and u.is_active = true and u.deleted_at is null and u.role = 'owner'
          ) then
            raise exception 'create_task requires an active Owner-created automation rule';
          end if;

          if length(btrim(coalesce(v_action->>'title',''))) < 2 then
            raise exception 'create_task action requires a title of at least 2 characters';
          end if;

          v_project_id := coalesce(nullif(v_action->>'project_id','')::uuid,
            nullif(v_run.event_payload->>'project_id','')::uuid,
            case when v_run.trigger_event='projects.created'
              then nullif(v_run.event_payload->>'entity_id','')::uuid end);
          v_client_id := coalesce(nullif(v_action->>'client_id','')::uuid,
            nullif(v_run.event_payload->>'client_id','')::uuid,
            case when v_run.trigger_event='clients.created'
              then nullif(v_run.event_payload->>'entity_id','')::uuid end);

          v_target_uid := nullif(v_action->>'assigned_to_uid','');
          if v_target_uid is null then
            case v_action->>'assignee_source'
              when 'client.assigned_to_user_id' then
                select c.assigned_to_user_id into v_target_uid
                from public.clients c where c.id=v_client_id;
              when 'project.owner_uid' then
                select pr.owner_uid into v_target_uid
                from public.projects pr where pr.id=v_project_id;
              else v_target_uid := null;
            end case;
          end if;

          if v_target_uid is not null and not exists (
            select 1 from public.app_users u
            where u.firebase_uid=v_target_uid and u.is_active=true and u.deleted_at is null
          ) then
            v_target_uid := null;
          end if;

          -- If the source entity has no active assignee, assign the generated
          -- follow-up to the active user who caused the event instead of
          -- silently creating an unowned task.
          if v_target_uid is null then
            select u.firebase_uid into v_target_uid
            from public.app_users u
            where u.firebase_uid in (
                nullif(v_run.event_payload->>'actor_uid',''),
                v_run.rule_created_by_uid
              )
              and u.is_active = true
              and u.deleted_at is null
            order by case
              when u.firebase_uid = nullif(v_run.event_payload->>'actor_uid','') then 0
              else 1
            end
            limit 1;
          end if;

          -- Never persist a stale/inactive event actor as the task creator.
          -- The active Owner who created the rule is the safe fallback.
          select u.firebase_uid into v_created_by_uid
          from public.app_users u
          where u.firebase_uid in (
              nullif(v_run.event_payload->>'actor_uid',''),
              v_run.rule_created_by_uid
            )
            and u.is_active = true
            and u.deleted_at is null
          order by case
            when u.firebase_uid = nullif(v_run.event_payload->>'actor_uid','') then 0
            else 1
          end
          limit 1;
          if v_created_by_uid is null then
            raise exception 'No active task creator is available for automation run';
          end if;

          v_due_at := coalesce(nullif(v_action->>'due_at','')::timestamptz,
            now() + make_interval(hours => coalesce((v_action->>'due_in_hours')::integer,24)));

          insert into public.tasks
            (title,description,status,priority,assigned_to_uid,created_by_uid,
             project_id,client_id,due_at,automation_generated,automation_run_id)
          values
            (btrim(v_action->>'title'),nullif(v_action->>'description',''),'todo',
             case when v_action->>'priority' in ('low','medium','high','urgent')
               then v_action->>'priority' else 'medium' end,
             v_target_uid,
             v_created_by_uid,
             v_project_id,v_client_id,v_due_at,true,v_run.id)
          returning id into v_task_id;

          v_result := jsonb_set(v_result,'{actions}',(v_result->'actions')||
            jsonb_build_array(jsonb_build_object('type',v_action_type,'status','succeeded',
              'task_id',v_task_id,'assigned_to_uid',v_target_uid)));

        else
          raise exception 'Unsupported automation action type: %',coalesce(v_action_type,'(missing)');
        end if;
      end loop;

      update public.automation_runs set status='succeeded',result=v_result,
        completed_at=now(),error_message=null where id=v_run.id;

    exception when others then
      update public.automation_runs
         set status=case when v_run.attempt_count+1>=5 then 'failed' else 'queued' end,
             error_message=left(sqlerrm,1000),
             result=jsonb_build_object('attempt',v_run.attempt_count+1,'retry_limit',5),
             next_attempt_at=now()+(least(60,power(2,v_run.attempt_count)::integer)*interval '1 minute'),
             completed_at=case when v_run.attempt_count+1>=5 then now() else null end
       where id=v_run.id;
    end;
    v_processed := v_processed+1;
  end loop;
  return v_processed;
end;
$function$;


-- Keep task assignment notices aligned with task titles and lifecycle.
-- Reassignment retires the previous assignee's task notices; deletion retires
-- every notice pointing at the deleted task. Reassignment creates a fresh notice.
create or replace function public.notify_task_assignee()
returns trigger
language plpgsql
security definer
set search_path to 'pg_catalog', 'public', 'pg_temp'
as $function$
begin
  if tg_op = 'DELETE' then
    update public.notifications
       set is_active = false,
           read_at = coalesce(read_at, now())
     where related_entity_type = 'task'
       and related_entity_id = old.id
       and is_active = true;
    return old;
  end if;

  if tg_op = 'UPDATE'
     and old.assigned_to_uid is distinct from new.assigned_to_uid
     and old.assigned_to_uid is not null then
    update public.notifications
       set is_active = false,
           read_at = coalesce(read_at, now())
     where recipient_uid = old.assigned_to_uid
       and related_entity_type = 'task'
       and related_entity_id = new.id
       and category in ('task', 'task_due_soon', 'task_overdue')
       and is_active = true;
  end if;

  -- Completing or cancelling a task retires its assignment and due-date
  -- notices immediately, rather than waiting for the recipient to open inbox.
  if tg_op = 'UPDATE'
     and old.status is distinct from new.status
     and new.status in ('done', 'cancelled') then
    update public.notifications
       set is_active = false,
           read_at = coalesce(read_at, now())
     where related_entity_type = 'task'
       and related_entity_id = new.id
       and category in ('task', 'task_due_soon', 'task_overdue')
       and is_active = true;
  end if;

  if new.assigned_to_uid is not null
     and new.status not in ('done', 'cancelled') then
    if tg_op = 'INSERT'
       or old.assigned_to_uid is distinct from new.assigned_to_uid
       or (tg_op = 'UPDATE'
           and old.status in ('done', 'cancelled')
           and new.status not in ('done', 'cancelled')) then
      insert into public.notifications(
        recipient_uid, title, body, category, related_entity_type,
        related_entity_id, read_at, is_active, created_at
      )
      values(
        new.assigned_to_uid,
        'مهمة جديدة مخصصة لك',
        new.title,
        'task',
        'task',
        new.id,
        null,
        true,
        now()
      )
      on conflict (recipient_uid, category, related_entity_id)
      do update set
        title = excluded.title,
        body = excluded.body,
        related_entity_type = excluded.related_entity_type,
        read_at = null,
        is_active = true,
        created_at = now();
    elsif old.title is distinct from new.title then
      update public.notifications
         set body = new.title
       where recipient_uid = new.assigned_to_uid
         and category = 'task'
         and related_entity_type = 'task'
         and related_entity_id = new.id
         and is_active = true;
    end if;
  end if;

  return new;
end;
$function$;

drop trigger if exists tasks_notify_assignee on public.tasks;
create trigger tasks_notify_assignee
after insert or update of assigned_to_uid, title, status or delete on public.tasks
for each row execute function public.notify_task_assignee();
