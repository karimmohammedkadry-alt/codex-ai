-- Move automation execution out of business-record transactions.
-- The source trigger only snapshots matching rules into automation_runs.
-- A pg_cron worker executes the snapshot in its own transaction.

create schema if not exists codex_private;
revoke all on schema codex_private from public, anon, authenticated;

alter table public.automation_runs
  add column if not exists event_key text,
  add column if not exists actions_snapshot jsonb,
  add column if not exists rule_created_by_uid text,
  add column if not exists attempt_count integer not null default 0,
  add column if not exists next_attempt_at timestamptz not null default now();

create unique index if not exists automation_runs_rule_event_key_uidx
  on public.automation_runs(rule_id, event_key)
  where event_key is not null;

create index if not exists automation_runs_due_queue_idx
  on public.automation_runs(next_attempt_at, started_at)
  where status = 'queued';

-- Older queued rows have no action snapshot. Do not execute them using a
-- possibly edited rule; surface them as skipped for explicit operator review.
update public.automation_runs
   set status = 'skipped',
       error_message = 'Legacy queued event has no immutable action snapshot; review and replay explicitly.',
       completed_at = now()
 where status = 'queued'
   and actions_snapshot is null;

create or replace function codex_private.enqueue_automation_event()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, codex_private
as $function$
declare
  v_event text;
  v_entity_type text;
  v_actor_uid text;
  v_payload jsonb;
  v_event_key text;
begin
  if pg_trigger_depth() > 1 then
    return new;
  end if;

  if tg_table_name = 'clients' and tg_op = 'INSERT' then
    v_event := 'clients.created';
    v_entity_type := 'client';
  elsif tg_table_name = 'projects' and tg_op = 'INSERT' then
    v_event := 'projects.created';
    v_entity_type := 'project';
  elsif tg_table_name = 'tasks' then
    if tg_op = 'INSERT' then
      if new.automation_generated then
        return new;
      end if;
      v_event := 'tasks.created';
    elsif tg_op = 'UPDATE'
      and old.status is distinct from new.status
      and new.status = 'done' then
      v_event := 'tasks.completed';
    else
      return new;
    end if;
    v_entity_type := 'task';
  elsif tg_table_name = 'client_payments'
    and (
      (tg_op = 'INSERT' and new.status = 'paid')
      or (
        tg_op = 'UPDATE'
        and old.status is distinct from new.status
        and new.status = 'paid'
      )
    ) then
    v_event := 'payments.received';
    v_entity_type := 'payment';
  elsif tg_table_name = 'client_contracts'
    and tg_op = 'UPDATE'
    and old.status is distinct from new.status
    and new.status = 'active' then
    v_event := 'contracts.activated';
    v_entity_type := 'contract';
  else
    return new;
  end if;

  v_actor_uid := coalesce(
    public.current_firebase_uid(),
    to_jsonb(new)->>'created_by_uid',
    to_jsonb(new)->>'owner_uid'
  );

  -- Keep automation history payloads minimal: never snapshot entire client,
  -- contract, or employee rows (which may contain personal/confidential data).
  v_payload := jsonb_build_object(
    'id', new.id,
    'entity_type', v_entity_type,
    'entity_id', new.id,
    'actor_uid', v_actor_uid
  );

  if tg_table_name = 'clients' then
    v_payload := v_payload || jsonb_build_object(
      'client_id', new.id,
      'source', to_jsonb(new)->'source'
    );
  elsif tg_table_name = 'projects' then
    v_payload := v_payload || jsonb_build_object(
      'project_id', new.id
    );
  elsif tg_table_name = 'tasks' then
    v_payload := v_payload || jsonb_build_object(
      'task_id', new.id,
      'project_id', to_jsonb(new)->'project_id',
      'client_id', to_jsonb(new)->'client_id',
      'status', to_jsonb(new)->'status',
      'priority', to_jsonb(new)->'priority',
      'assigned_to_uid', to_jsonb(new)->'assigned_to_uid',
      'due_at', to_jsonb(new)->'due_at'
    );
  elsif tg_table_name = 'client_payments' then
    v_payload := v_payload || jsonb_build_object(
      'client_id', to_jsonb(new)->'client_id',
      'project_id', to_jsonb(new)->'project_id',
      'amount', to_jsonb(new)->'amount',
      'currency', to_jsonb(new)->'currency',
      'status', to_jsonb(new)->'status'
    );
  elsif tg_table_name = 'client_contracts' then
    v_payload := v_payload || jsonb_build_object(
      'client_id', to_jsonb(new)->'client_id',
      'project_id', to_jsonb(new)->'project_id',
      'contract_number', to_jsonb(new)->'contract_number'
    );
  end if;

  -- Creation events are unique by entity. State-transition events include
  -- the transaction ID so a later legitimate transition remains a new event.
  v_event_key := md5(
    concat_ws(
      ':',
      v_event,
      v_entity_type,
      new.id::text,
      case when tg_op = 'INSERT' then 'created' else txid_current()::text end
    )
  );

  insert into public.automation_runs (
    rule_id,
    trigger_event,
    event_payload,
    status,
    started_at,
    event_key,
    actions_snapshot,
    rule_created_by_uid,
    attempt_count,
    next_attempt_at
  )
  select
    r.id,
    v_event,
    v_payload,
    'queued',
    now(),
    v_event_key,
    r.actions,
    r.created_by_uid,
    0,
    now()
  from public.automation_rules as r
  where r.is_active = true
    and r.trigger_event = v_event
    and not exists (
      select 1
      from jsonb_each(r.conditions) as condition_entry
      where coalesce(v_payload->condition_entry.key, 'null'::jsonb)
        <> condition_entry.value
    )
  on conflict (rule_id, event_key) where event_key is not null
  do nothing;

  return new;
end;
$function$;

revoke all on function codex_private.enqueue_automation_event()
  from public, anon, authenticated;

create or replace function codex_private.process_automation_queue(
  p_batch_size integer default 20
)
returns integer
language plpgsql
security definer
set search_path = pg_catalog, public, codex_private
as $function$
declare
  v_run record;
  v_action jsonb;
  v_action_type text;
  v_target_uid text;
  v_task_id uuid;
  v_result jsonb;
  v_processed integer := 0;
  v_action_count integer;
begin
  if p_batch_size is null or p_batch_size < 1 or p_batch_size > 100 then
    raise exception 'Automation batch size must be between 1 and 100'
      using errcode = '22023';
  end if;

  for v_run in
    select
      ar.id,
      ar.rule_id,
      ar.trigger_event,
      ar.event_payload,
      ar.actions_snapshot,
      ar.rule_created_by_uid,
      ar.attempt_count
    from public.automation_runs as ar
    where ar.status = 'queued'
      and ar.next_attempt_at <= now()
      and ar.actions_snapshot is not null
    order by ar.next_attempt_at, ar.started_at, ar.id
    limit p_batch_size
    for update skip locked
  loop
    update public.automation_runs
       set status = 'running',
           attempt_count = v_run.attempt_count + 1,
           started_at = now(),
           completed_at = null,
           error_message = null
     where id = v_run.id;

    begin
      if jsonb_typeof(v_run.actions_snapshot) <> 'array' then
        raise exception 'Automation actions snapshot must be a JSON array';
      end if;

      v_action_count := jsonb_array_length(v_run.actions_snapshot);
      if v_action_count < 1 or v_action_count > 5 then
        raise exception 'Automation rule must contain between 1 and 5 actions';
      end if;

      v_result := jsonb_build_object('actions', jsonb_build_array());

      for v_action in
        select value from jsonb_array_elements(v_run.actions_snapshot)
      loop
        if jsonb_typeof(v_action) <> 'object' then
          raise exception 'Automation action entries must be objects';
        end if;

        v_action_type := v_action->>'type';

        if v_action_type = 'notify_owner' then
          insert into public.notifications (
            recipient_uid, title, body, category,
            related_entity_type, related_entity_id
          )
          select
            u.firebase_uid,
            coalesce(nullif(v_action->>'title',''), 'تنبيه أتمتة CODEX'),
            coalesce(nullif(v_action->>'body',''), 'حدث: ' || v_run.trigger_event),
            'automation',
            v_run.event_payload->>'entity_type',
            nullif(v_run.event_payload->>'entity_id','')::uuid
          from public.app_users as u
          where u.is_active = true and u.role = 'owner';

          v_result := jsonb_set(
            v_result, '{actions}',
            (v_result->'actions') || jsonb_build_array(
              jsonb_build_object('type', v_action_type, 'status', 'succeeded')
            )
          );

        elsif v_action_type = 'notify_user' then
          v_target_uid := coalesce(
            nullif(v_action->>'user_uid',''),
            nullif(v_run.event_payload->>'assigned_to_uid',''),
            nullif(v_run.event_payload->>'actor_uid','')
          );

          if v_target_uid is null or not exists (
            select 1 from public.app_users as u
            where u.firebase_uid = v_target_uid and u.is_active = true
          ) then
            raise exception 'notify_user target is missing or inactive';
          end if;

          insert into public.notifications (
            recipient_uid, title, body, category,
            related_entity_type, related_entity_id
          )
          values (
            v_target_uid,
            coalesce(nullif(v_action->>'title',''), 'تنبيه CODEX'),
            coalesce(nullif(v_action->>'body',''), 'حدث: ' || v_run.trigger_event),
            'automation',
            v_run.event_payload->>'entity_type',
            nullif(v_run.event_payload->>'entity_id','')::uuid
          );

          v_result := jsonb_set(
            v_result, '{actions}',
            (v_result->'actions') || jsonb_build_array(
              jsonb_build_object('type', v_action_type, 'status', 'succeeded')
            )
          );

        elsif v_action_type = 'create_task' then
          if length(btrim(coalesce(v_action->>'title',''))) < 2 then
            raise exception 'create_task action requires a title of at least 2 characters';
          end if;

          v_target_uid := coalesce(
            nullif(v_action->>'assigned_to_uid',''),
            nullif(v_run.event_payload->>'actor_uid',''),
            v_run.rule_created_by_uid
          );

          if v_target_uid is null or not exists (
            select 1 from public.app_users as u
            where u.firebase_uid = v_target_uid and u.is_active = true
          ) then
            raise exception 'create_task assignee is missing or inactive';
          end if;

          insert into public.tasks (
            title, description, status, priority,
            assigned_to_uid, created_by_uid,
            project_id, client_id, due_at,
            automation_generated, automation_run_id
          )
          values (
            btrim(v_action->>'title'),
            nullif(v_action->>'description',''),
            'todo',
            case when v_action->>'priority' in ('low','medium','high','urgent')
              then v_action->>'priority' else 'medium' end,
            v_target_uid,
            coalesce(nullif(v_run.event_payload->>'actor_uid',''), v_run.rule_created_by_uid),
            coalesce(
              nullif(v_action->>'project_id','')::uuid,
              nullif(v_run.event_payload->>'project_id','')::uuid,
              case when v_run.trigger_event = 'projects.created'
                then nullif(v_run.event_payload->>'entity_id','')::uuid end
            ),
            coalesce(
              nullif(v_action->>'client_id','')::uuid,
              nullif(v_run.event_payload->>'client_id','')::uuid,
              case when v_run.trigger_event = 'clients.created'
                then nullif(v_run.event_payload->>'entity_id','')::uuid end
            ),
            nullif(v_action->>'due_at','')::timestamptz,
            true,
            v_run.id
          )
          returning id into v_task_id;

          v_result := jsonb_set(
            v_result, '{actions}',
            (v_result->'actions') || jsonb_build_array(
              jsonb_build_object(
                'type', v_action_type,
                'status', 'succeeded',
                'task_id', v_task_id
              )
            )
          );

        else
          raise exception 'Unsupported automation action type: %',
            coalesce(v_action_type, '(missing)');
        end if;
      end loop;

      update public.automation_runs
         set status = 'succeeded',
             result = v_result,
             completed_at = now(),
             error_message = null
       where id = v_run.id;

    exception when others then
      -- Action writes in this block roll back together. The attempt counter
      -- was incremented before the block and remains available for backoff.
      update public.automation_runs
         set status = case when v_run.attempt_count + 1 >= 5
                           then 'failed' else 'queued' end,
             error_message = left(sqlerrm, 1000),
             result = jsonb_build_object(
               'attempt', v_run.attempt_count + 1,
               'retry_limit', 5
             ),
             next_attempt_at = now() + (
               least(60, power(2, v_run.attempt_count)::integer) * interval '1 minute'
             ),
             completed_at = case when v_run.attempt_count + 1 >= 5
                                 then now() else null end
       where id = v_run.id;
    end;

    v_processed := v_processed + 1;
  end loop;

  return v_processed;
end;
$function$;

revoke all on function codex_private.process_automation_queue(integer)
  from public, anon, authenticated;

-- Replace the former synchronous trigger with an enqueue-only trigger.
drop trigger if exists codex_automation_clients on public.clients;
drop trigger if exists codex_automation_projects on public.projects;
drop trigger if exists codex_automation_tasks on public.tasks;
drop trigger if exists codex_automation_payments on public.client_payments;
drop trigger if exists codex_automation_contracts on public.client_contracts;

create trigger codex_automation_clients
  after insert on public.clients
  for each row execute function codex_private.enqueue_automation_event();

create trigger codex_automation_projects
  after insert on public.projects
  for each row execute function codex_private.enqueue_automation_event();

create trigger codex_automation_tasks
  after insert or update of status on public.tasks
  for each row execute function codex_private.enqueue_automation_event();

drop trigger if exists codex_automation_payments_insert on public.client_payments;
create trigger codex_automation_payments_insert
  after insert on public.client_payments
  for each row execute function codex_private.enqueue_automation_event();

create trigger codex_automation_payments
  after update of status on public.client_payments
  for each row execute function codex_private.enqueue_automation_event();

create trigger codex_automation_contracts
  after update of status on public.client_contracts
  for each row execute function codex_private.enqueue_automation_event();

-- Supabase already uses pg_cron for scheduled infrastructure and invoice jobs.
select cron.unschedule(jobid)
from cron.job
where jobname = 'codex-automation-queue';

select cron.schedule(
  'codex-automation-queue',
  '* * * * *',
  'select codex_private.process_automation_queue(20);'
);
