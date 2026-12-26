-- Queue business events for an authenticated employee to explicitly request AI analysis.
-- This migration is source-only on D9 until separately approved for Production.

create table if not exists public.codex_ai_automation_requests (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.codex_ai_agents(id) on delete restrict,
  event_key text not null unique,
  trigger_event text not null check (trigger_event in (
    'clients.created', 'projects.created', 'tasks.created',
    'tasks.completed', 'payments.received', 'contracts.activated'
  )),
  event_payload jsonb not null default '{}'::jsonb check (jsonb_typeof(event_payload) = 'object'),
  requested_by_uid text,
  status text not null default 'pending' check (status in (
    'pending', 'processing', 'completed', 'awaiting_approval', 'failed', 'expired'
  )),
  attempt_count integer not null default 0 check (attempt_count between 0 and 3),
  claimed_by_uid text,
  lease_expires_at timestamptz,
  agent_run_id uuid references public.codex_ai_agent_runs(id) on delete set null,
  result_summary text,
  error_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);

create index if not exists codex_ai_automation_requests_queue_idx
  on public.codex_ai_automation_requests (status, created_at desc);

create index if not exists codex_ai_automation_requests_requester_idx
  on public.codex_ai_automation_requests (requested_by_uid, created_at desc);

alter table public.codex_ai_automation_requests enable row level security;

revoke all on table public.codex_ai_automation_requests from anon, authenticated;
grant select on table public.codex_ai_automation_requests to authenticated;
grant all on table public.codex_ai_automation_requests to service_role;

create policy codex_ai_automation_requests_read
  on public.codex_ai_automation_requests
  for select to authenticated
  using (
    (select public.has_codex_permission('ai.view')) is true
    and exists (
      select 1
      from public.app_users u
      where u.firebase_uid = private.current_firebase_uid()
        and u.is_active = true
    )
  );

create or replace function public.claim_codex_ai_automation_request(p_request_id uuid)
returns table (
  id uuid,
  agent_id uuid,
  trigger_event text,
  event_payload jsonb,
  attempt_count integer
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid text;
begin
  v_uid := private.current_firebase_uid();
  if v_uid is null
     or not public.has_codex_permission('ai.view')
     or not exists (
       select 1 from public.app_users u
       where u.firebase_uid = v_uid and u.is_active = true
     ) then
    raise exception 'AI view permission and an active employee session are required'
      using errcode = '42501';
  end if;

  update public.codex_ai_automation_requests r
     set status = 'failed',
         error_message = 'Request exhausted its retry lease.',
         completed_at = now(),
         lease_expires_at = null,
         updated_at = now()
   where r.status = 'processing'
     and r.lease_expires_at < now()
     and r.attempt_count >= 3;

  return query
  update public.codex_ai_automation_requests r
     set status = 'processing',
         claimed_by_uid = v_uid,
         attempt_count = r.attempt_count + 1,
         lease_expires_at = now() + interval '5 minutes',
         error_message = null,
         completed_at = null,
         updated_at = now()
   where r.id = p_request_id
     and r.attempt_count < 3
     and (
       r.status in ('pending', 'failed')
       or (r.status = 'processing' and r.lease_expires_at < now())
     )
  returning r.id, r.agent_id, r.trigger_event, r.event_payload, r.attempt_count;
end;
$function$;

revoke all on function public.claim_codex_ai_automation_request(uuid) from public, anon;
grant execute on function public.claim_codex_ai_automation_request(uuid) to authenticated;

create or replace function codex_private.enqueue_codex_ai_automation_request()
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
  v_agent_id uuid;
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
      if new.automation_generated then return new; end if;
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
      or (tg_op = 'UPDATE' and old.status is distinct from new.status and new.status = 'paid')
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

  select a.id into v_agent_id
  from public.codex_ai_agents a
  where a.agent_key = 'codex_operations_assistant'
    and a.enabled = true
  limit 1;

  if v_agent_id is null then
    return new;
  end if;

  v_actor_uid := coalesce(
    private.current_firebase_uid(),
    to_jsonb(new)->>'created_by_uid',
    to_jsonb(new)->>'owner_uid'
  );

  v_payload := jsonb_build_object(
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
    v_payload := v_payload || jsonb_build_object('project_id', new.id);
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

  v_event_key := md5(concat_ws(
    ':', v_event, v_entity_type, new.id::text,
    case when tg_op = 'INSERT' then 'created' else txid_current()::text end
  ));

  insert into public.codex_ai_automation_requests (
    agent_id, event_key, trigger_event, event_payload, requested_by_uid
  ) values (
    v_agent_id, v_event_key, v_event, v_payload, v_actor_uid
  )
  on conflict (event_key) do nothing;

  return new;
end;
$function$;

revoke all on function codex_private.enqueue_codex_ai_automation_request()
  from public, anon, authenticated;

drop trigger if exists codex_ai_agent_request_clients on public.clients;
create trigger codex_ai_agent_request_clients
  after insert on public.clients
  for each row execute function codex_private.enqueue_codex_ai_automation_request();

drop trigger if exists codex_ai_agent_request_projects on public.projects;
create trigger codex_ai_agent_request_projects
  after insert on public.projects
  for each row execute function codex_private.enqueue_codex_ai_automation_request();

drop trigger if exists codex_ai_agent_request_tasks on public.tasks;
create trigger codex_ai_agent_request_tasks
  after insert or update of status on public.tasks
  for each row execute function codex_private.enqueue_codex_ai_automation_request();

drop trigger if exists codex_ai_agent_request_payments_insert on public.client_payments;
create trigger codex_ai_agent_request_payments_insert
  after insert on public.client_payments
  for each row execute function codex_private.enqueue_codex_ai_automation_request();

drop trigger if exists codex_ai_agent_request_payments_update on public.client_payments;
create trigger codex_ai_agent_request_payments_update
  after update of status on public.client_payments
  for each row execute function codex_private.enqueue_codex_ai_automation_request();

drop trigger if exists codex_ai_agent_request_contracts on public.client_contracts;
create trigger codex_ai_agent_request_contracts
  after update of status on public.client_contracts
  for each row execute function codex_private.enqueue_codex_ai_automation_request();

create or replace function codex_private.cleanup_codex_ai_automation_requests()
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, codex_private
as $function$
begin
  update public.codex_ai_automation_requests
     set status = 'expired',
         error_message = 'Request expired before an employee reviewed it.',
         completed_at = now(),
         updated_at = now()
   where status = 'pending'
     and created_at < now() - interval '30 days';

  delete from public.codex_ai_automation_requests
   where status in ('completed', 'awaiting_approval', 'failed', 'expired')
     and created_at < now() - interval '90 days';
end;
$function$;

revoke all on function codex_private.cleanup_codex_ai_automation_requests()
  from public, anon, authenticated;

select cron.unschedule(jobid)
from cron.job
where jobname = 'codex-ai-automation-request-retention';

select cron.schedule(
  'codex-ai-automation-request-retention',
  '17 3 * * *',
  'select codex_private.cleanup_codex_ai_automation_requests();'
);
