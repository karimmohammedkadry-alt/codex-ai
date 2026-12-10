create schema if not exists codex_private;
revoke all on schema codex_private from public, anon, authenticated;

alter table public.tasks
  add column if not exists automation_generated boolean not null default false,
  add column if not exists automation_run_id uuid references public.automation_runs(id) on delete set null;

create index if not exists automation_runs_queue_idx on public.automation_runs(status, started_at) where status='queued';
create index if not exists automation_rules_active_trigger_idx on public.automation_rules(trigger_event) where is_active=true;
revoke insert, update, delete on public.automation_runs from anon, authenticated;
grant select on public.automation_runs to authenticated;

create or replace function codex_private.enqueue_automation_event()
returns trigger language plpgsql security definer
set search_path=pg_catalog, public, codex_private
as $$
declare
 v_event text; v_entity_type text; v_entity_id uuid; v_title text; v_actor_uid text; v_payload jsonb;
begin
 v_actor_uid:=public.current_firebase_uid();
 if tg_table_name='clients' then
  if tg_op<>'INSERT' then return new; end if;
  v_event:='clients.created'; v_entity_type:='client'; v_entity_id:=new.id; v_title:=new.full_name;
  v_payload:=jsonb_build_object('entity_type',v_entity_type,'entity_id',v_entity_id,'entity_title',v_title,'client_id',new.id,'actor_uid',v_actor_uid,'source',new.source);
 elsif tg_table_name='projects' then
  if tg_op<>'INSERT' then return new; end if;
  v_event:='projects.created'; v_entity_type:='project'; v_entity_id:=new.id; v_title:=new.name;
  v_payload:=jsonb_build_object('entity_type',v_entity_type,'entity_id',v_entity_id,'entity_title',v_title,'project_id',new.id,'actor_uid',v_actor_uid);
 elsif tg_table_name='tasks' then
  if tg_op='INSERT' then
   if new.automation_generated then return new; end if;
   v_event:='tasks.created';
  elsif tg_op='UPDATE' and new.status='done' and old.status is distinct from 'done' then
   v_event:='tasks.completed';
  else return new;
  end if;
  v_entity_type:='task'; v_entity_id:=new.id; v_title:=new.title;
  v_payload:=jsonb_build_object('entity_type',v_entity_type,'entity_id',v_entity_id,'entity_title',v_title,'task_id',new.id,'project_id',new.project_id,'client_id',new.client_id,'actor_uid',v_actor_uid,'assigned_to_uid',new.assigned_to_uid);
 elsif tg_table_name='client_payments' then
  if tg_op<>'UPDATE' or new.status<>'paid' or old.status is not distinct from 'paid' then return new; end if;
  v_event:='payments.received'; v_entity_type:='payment'; v_entity_id:=new.id; v_title:=coalesce(new.milestone_name,'دفعة عميل');
  v_payload:=jsonb_build_object('entity_type',v_entity_type,'entity_id',v_entity_id,'entity_title',v_title,'client_id',new.client_id,'project_id',new.project_id,'amount',new.amount,'currency',new.currency,'actor_uid',v_actor_uid);
 elsif tg_table_name='client_contracts' then
  if tg_op<>'UPDATE' or new.status<>'active' or old.status is not distinct from 'active' then return new; end if;
  v_event:='contracts.activated'; v_entity_type:='contract'; v_entity_id:=new.id; v_title:=new.title;
  v_payload:=jsonb_build_object('entity_type',v_entity_type,'entity_id',v_entity_id,'entity_title',v_title,'client_id',new.client_id,'project_id',new.project_id,'contract_number',new.contract_number,'actor_uid',v_actor_uid);
 else return new;
 end if;

 insert into public.automation_runs(rule_id,trigger_event,event_payload,status)
 select r.id,v_event,coalesce(v_payload,'{}'::jsonb),'queued'
 from public.automation_rules r
 where r.is_active=true and r.trigger_event=v_event and r.conditions='{}'::jsonb;
 return new;
end; $$;

revoke all on function codex_private.enqueue_automation_event() from public, anon, authenticated;

drop trigger if exists codex_automation_clients_created on public.clients;
create trigger codex_automation_clients_created after insert on public.clients for each row execute function codex_private.enqueue_automation_event();
drop trigger if exists codex_automation_projects_created on public.projects;
create trigger codex_automation_projects_created after insert on public.projects for each row execute function codex_private.enqueue_automation_event();
drop trigger if exists codex_automation_tasks_events on public.tasks;
create trigger codex_automation_tasks_events after insert or update of status on public.tasks for each row execute function codex_private.enqueue_automation_event();
drop trigger if exists codex_automation_payments_received on public.client_payments;
create trigger codex_automation_payments_received after update of status on public.client_payments for each row execute function codex_private.enqueue_automation_event();
drop trigger if exists codex_automation_contracts_activated on public.client_contracts;
create trigger codex_automation_contracts_activated after update of status on public.client_contracts for each row execute function codex_private.enqueue_automation_event();
