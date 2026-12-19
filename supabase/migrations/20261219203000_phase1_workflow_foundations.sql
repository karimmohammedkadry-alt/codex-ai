alter table public.tasks add column if not exists start_at timestamptz;
create table if not exists public.task_dependencies (
 id uuid primary key default gen_random_uuid(),
 task_id uuid not null references public.tasks(id) on delete cascade,
 depends_on_task_id uuid not null references public.tasks(id) on delete cascade,
 created_by_uid text not null default private.current_firebase_uid(),
 created_at timestamptz not null default now(),
 constraint task_dependencies_no_self check(task_id <> depends_on_task_id),
 constraint task_dependencies_pair unique(task_id,depends_on_task_id)
);
create index if not exists task_dependencies_depends_idx on public.task_dependencies(depends_on_task_id);
create or replace function private.validate_task_dependency() returns trigger language plpgsql set search_path='' as $$
declare p1 uuid; p2 uuid; cyc boolean;
begin
 if not private.is_active_codex_account() or not private.has_codex_permission('tasks.manage') then raise exception 'Not authorized'; end if;
 select project_id into p1 from public.tasks where id=new.task_id for update;
 select project_id into p2 from public.tasks where id=new.depends_on_task_id for update;
 if p1 is null or p2 is null or p1<>p2 then raise exception 'Dependencies must be within one project'; end if;
 with recursive reach(id) as (
  select new.depends_on_task_id
  union
  select d.depends_on_task_id from public.task_dependencies d join reach r on d.task_id=r.id
 ) select exists(select 1 from reach where id=new.task_id) into cyc;
 if cyc then raise exception 'Dependency cycle detected'; end if;
 return new;
end $$;
drop trigger if exists task_dependencies_validate on public.task_dependencies;
create trigger task_dependencies_validate before insert or update of task_id,depends_on_task_id on public.task_dependencies for each row execute function private.validate_task_dependency();
alter table public.task_dependencies enable row level security;
drop policy if exists task_dependencies_read on public.task_dependencies;
create policy task_dependencies_read on public.task_dependencies for select to authenticated using (
 exists(select 1 from public.tasks t where t.id=task_id and (private.has_codex_permission('tasks.manage_team') or t.assigned_to_uid=private.current_firebase_uid() or t.created_by_uid=private.current_firebase_uid()))
);
drop policy if exists task_dependencies_manage on public.task_dependencies;
create policy task_dependencies_manage on public.task_dependencies for all to authenticated using(private.is_active_codex_account() and private.has_codex_permission('tasks.manage')) with check(private.is_active_codex_account() and private.has_codex_permission('tasks.manage'));
grant select,insert,update,delete on public.task_dependencies to authenticated;

create table if not exists public.contract_documents(
 id uuid primary key default gen_random_uuid(),
 contract_id uuid not null references public.client_contracts(id) on delete cascade,
 file_name text not null,
 storage_path text not null unique,
 mime_type text,
 file_size_bytes bigint check(file_size_bytes is null or file_size_bytes>=0),
 uploaded_by_uid text not null default private.current_firebase_uid(),
 created_at timestamptz not null default now()
);
alter table public.contract_documents enable row level security;
drop policy if exists contract_documents_read on public.contract_documents;
create policy contract_documents_read on public.contract_documents for select to authenticated using(private.is_active_codex_account() and (private.has_codex_permission('contracts.view') or private.has_codex_permission('contracts.manage')));
drop policy if exists contract_documents_insert on public.contract_documents;
create policy contract_documents_insert on public.contract_documents for insert to authenticated with check(private.is_active_codex_account() and private.has_codex_permission('contracts.manage') and uploaded_by_uid=private.current_firebase_uid());
drop policy if exists contract_documents_delete on public.contract_documents;
create policy contract_documents_delete on public.contract_documents for delete to authenticated using(private.is_active_codex_account() and private.has_codex_permission('contracts.manage'));
grant select,insert,delete on public.contract_documents to authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('codex-contract-documents','codex-contract-documents',false,26214400,array['application/pdf','image/jpeg','image/png','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document']) on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists codex_contract_documents_read on storage.objects;
create policy codex_contract_documents_read on storage.objects for select to authenticated using(bucket_id='codex-contract-documents' and private.is_active_codex_account() and (private.has_codex_permission('contracts.view') or private.has_codex_permission('contracts.manage')));
drop policy if exists codex_contract_documents_insert on storage.objects;
create policy codex_contract_documents_insert on storage.objects for insert to authenticated with check(bucket_id='codex-contract-documents' and private.is_active_codex_account() and private.has_codex_permission('contracts.manage'));
drop policy if exists codex_contract_documents_delete on storage.objects;
create policy codex_contract_documents_delete on storage.objects for delete to authenticated using(bucket_id='codex-contract-documents' and private.is_active_codex_account() and private.has_codex_permission('contracts.manage'));
alter table public.contract_signatures add column if not exists provider_request_id text, add column if not exists provider_status text, add column if not exists signing_url text, add column if not exists sent_at timestamptz, add column if not exists declined_at timestamptz, add column if not exists expires_at timestamptz, add column if not exists last_provider_event_at timestamptz;
create unique index if not exists contract_signatures_provider_request_uidx on public.contract_signatures(provider_name,provider_request_id) where provider_name is not null and provider_request_id is not null;
create table if not exists public.contract_signature_events(
 id uuid primary key default gen_random_uuid(),
 signature_id uuid not null references public.contract_signatures(id) on delete cascade,
 provider_name text not null,
 provider_event_id text not null,
 event_type text not null,
 event_payload jsonb not null default '{}'::jsonb,
 received_at timestamptz not null default now(),
 unique(provider_name,provider_event_id)
);
alter table public.contract_signature_events enable row level security;
drop policy if exists contract_signature_events_read on public.contract_signature_events;
create policy contract_signature_events_read on public.contract_signature_events for select to authenticated using(private.is_active_codex_account() and (private.has_codex_permission('signatures.view') or private.has_codex_permission('signatures.manage')));
grant select on public.contract_signature_events to authenticated;

create table if not exists public.codex_ai_agents(
 id uuid primary key default gen_random_uuid(), name text not null, description text, department_key text,
 system_instructions text not null default '', enabled boolean not null default false,
 created_by_uid text not null default private.current_firebase_uid(), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.codex_ai_agent_tools(
 id uuid primary key default gen_random_uuid(), agent_id uuid not null references public.codex_ai_agents(id) on delete cascade,
 tool_key text not null, permission_key text not null, input_schema jsonb not null default '{}'::jsonb,
 approval_required boolean not null default true, enabled boolean not null default false, created_at timestamptz not null default now(),
 unique(agent_id,tool_key)
);
create table if not exists public.codex_ai_agent_runs(
 id uuid primary key default gen_random_uuid(), agent_id uuid not null references public.codex_ai_agents(id) on delete restrict,
 requested_by_uid text not null default private.current_firebase_uid(),
 status text not null default 'queued' check(status in ('queued','running','awaiting_approval','succeeded','failed','cancelled')),
 input_summary text, output_summary text, tool_trace jsonb not null default '[]'::jsonb, error_message text,
 started_at timestamptz, finished_at timestamptz, created_at timestamptz not null default now()
);
create table if not exists public.codex_ai_agent_memory(
 id uuid primary key default gen_random_uuid(), agent_id uuid not null references public.codex_ai_agents(id) on delete cascade,
 owner_uid text, memory_key text not null, memory_value jsonb not null, source_run_id uuid references public.codex_ai_agent_runs(id) on delete set null,
 expires_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 unique(agent_id,owner_uid,memory_key)
);
create index if not exists codex_ai_agent_runs_owner_idx on public.codex_ai_agent_runs(requested_by_uid,created_at desc);
alter table public.codex_ai_agents enable row level security;
alter table public.codex_ai_agent_tools enable row level security;
alter table public.codex_ai_agent_runs enable row level security;
alter table public.codex_ai_agent_memory enable row level security;
drop policy if exists codex_ai_agents_read on public.codex_ai_agents;
create policy codex_ai_agents_read on public.codex_ai_agents for select to authenticated using(private.is_active_codex_account() and private.has_codex_permission('ai.view'));
drop policy if exists codex_ai_agents_manage on public.codex_ai_agents;
create policy codex_ai_agents_manage on public.codex_ai_agents for all to authenticated using(private.is_active_codex_account() and private.has_codex_permission('ai.manage')) with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
drop policy if exists codex_ai_tools_read on public.codex_ai_agent_tools;
create policy codex_ai_tools_read on public.codex_ai_agent_tools for select to authenticated using(private.is_active_codex_account() and private.has_codex_permission('ai.view'));
drop policy if exists codex_ai_tools_manage on public.codex_ai_agent_tools;
create policy codex_ai_tools_manage on public.codex_ai_agent_tools for all to authenticated using(private.is_active_codex_account() and private.has_codex_permission('ai.manage')) with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
drop policy if exists codex_ai_runs_read on public.codex_ai_agent_runs;
create policy codex_ai_runs_read on public.codex_ai_agent_runs for select to authenticated using(private.is_active_codex_account() and (private.has_codex_permission('ai.manage') or requested_by_uid=private.current_firebase_uid()));
drop policy if exists codex_ai_runs_insert on public.codex_ai_agent_runs;
create policy codex_ai_runs_insert on public.codex_ai_agent_runs for insert to authenticated with check(private.is_active_codex_account() and private.has_codex_permission('ai.view') and requested_by_uid=private.current_firebase_uid() and status='queued' and started_at is null and finished_at is null);
drop policy if exists codex_ai_memory_read on public.codex_ai_agent_memory;
create policy codex_ai_memory_read on public.codex_ai_agent_memory for select to authenticated using(private.is_active_codex_account() and private.has_codex_permission('ai.view') and (owner_uid is null or owner_uid=private.current_firebase_uid() or private.has_codex_permission('ai.manage')));
drop policy if exists codex_ai_memory_manage on public.codex_ai_agent_memory;
create policy codex_ai_memory_manage on public.codex_ai_agent_memory for all to authenticated using(private.is_active_codex_account() and private.has_codex_permission('ai.manage')) with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
grant select,insert,update,delete on public.codex_ai_agents,public.codex_ai_agent_tools,public.codex_ai_agent_memory to authenticated;
grant select,insert on public.codex_ai_agent_runs to authenticated;

-- Extend the initial agent schema with stable identities, model controls, risk labels,
-- approval records, and queryable tool-call traces.

alter table public.codex_ai_agents
  add column if not exists agent_key text,
  add column if not exists model_provider text not null default 'gemini',
  add column if not exists model_name text,
  add column if not exists requires_approval_by_default boolean not null default true,
  add column if not exists memory_enabled boolean not null default true,
  add column if not exists max_tool_calls_per_run integer not null default 8;

update public.codex_ai_agents
   set agent_key = 'agent-' || id::text
 where agent_key is null;

alter table public.codex_ai_agents
  alter column agent_key set not null;

create unique index if not exists codex_ai_agents_agent_key_uidx
  on public.codex_ai_agents(agent_key);

alter table public.codex_ai_agents
  drop constraint if exists codex_ai_agents_max_tool_calls_check;
alter table public.codex_ai_agents
  add constraint codex_ai_agents_max_tool_calls_check
  check (max_tool_calls_per_run between 1 and 50);

alter table public.codex_ai_agent_tools
  add column if not exists risk_level text not null default 'medium';

alter table public.codex_ai_agent_tools
  drop constraint if exists codex_ai_agent_tools_risk_level_check;
alter table public.codex_ai_agent_tools
  add constraint codex_ai_agent_tools_risk_level_check
  check (risk_level in ('low','medium','high','critical'));

do $$
begin
  if not exists (
    select 1 from pg_catalog.pg_constraint
     where conname = 'codex_ai_agent_tools_permission_key_fkey'
       and conrelid = 'public.codex_ai_agent_tools'::regclass
  ) then
    alter table public.codex_ai_agent_tools
      add constraint codex_ai_agent_tools_permission_key_fkey
      foreign key (permission_key) references public.permissions(permission_key)
      on delete restrict;
  end if;
end
$$;

alter table public.codex_ai_agent_runs
  add column if not exists approval_required boolean not null default true,
  add column if not exists approved_by_uid text references public.app_users(firebase_uid),
  add column if not exists approved_at timestamptz,
  add column if not exists model_provider text,
  add column if not exists model_name text,
  add column if not exists input_tokens integer,
  add column if not exists output_tokens integer,
  add column if not exists estimated_cost numeric(14,6),
  add column if not exists cancelled_at timestamptz;

alter table public.codex_ai_agent_runs
  drop constraint if exists codex_ai_agent_runs_usage_nonnegative_check;
alter table public.codex_ai_agent_runs
  add constraint codex_ai_agent_runs_usage_nonnegative_check
  check (
    (input_tokens is null or input_tokens >= 0)
    and (output_tokens is null or output_tokens >= 0)
    and (estimated_cost is null or estimated_cost >= 0)
  );

alter table public.codex_ai_agent_memory
  add column if not exists memory_type text not null default 'context';
create unique index if not exists codex_ai_agent_memory_user_key_uidx
  on public.codex_ai_agent_memory(agent_id,owner_uid,memory_key)
  where owner_uid is not null;
create unique index if not exists codex_ai_agent_memory_global_key_uidx
  on public.codex_ai_agent_memory(agent_id,memory_key)
  where owner_uid is null;

alter table public.task_dependencies
  add column if not exists dependency_type text not null default 'finish_to_start',
  add column if not exists lag_minutes integer not null default 0;
alter table public.task_dependencies
  drop constraint if exists task_dependencies_dependency_type_check;
alter table public.task_dependencies
  add constraint task_dependencies_dependency_type_check
  check (dependency_type in ('finish_to_start','start_to_start','finish_to_finish','start_to_finish'));
alter table public.task_dependencies
  drop constraint if exists task_dependencies_lag_minutes_check;
alter table public.task_dependencies
  add constraint task_dependencies_lag_minutes_check
  check (lag_minutes between 0 and 525600);

create table if not exists public.codex_ai_agent_run_approvals (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null references public.codex_ai_agent_runs(id) on delete cascade,
  requested_by_uid text not null references public.app_users(firebase_uid),
  decision text not null default 'pending' check (decision in ('pending','approved','rejected')),
  reviewed_by_uid text references public.app_users(firebase_uid),
  review_comment text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create unique index if not exists codex_ai_agent_run_pending_approval_uidx
  on public.codex_ai_agent_run_approvals(run_id)
  where decision = 'pending';

create table if not exists public.codex_ai_agent_tool_calls (
  id uuid primary key default gen_random_uuid(),
  run_id uuid not null references public.codex_ai_agent_runs(id) on delete cascade,
  agent_tool_id uuid references public.codex_ai_agent_tools(id) on delete set null,
  tool_key text not null,
  permission_key text not null references public.permissions(permission_key) on delete restrict,
  status text not null default 'proposed'
    check (status in ('proposed','awaiting_approval','approved','rejected','running','succeeded','failed')),
  approval_required boolean not null default true,
  input_payload jsonb not null default '{}'::jsonb,
  output_summary text,
  error_message text,
  requested_by_uid text not null references public.app_users(firebase_uid),
  approved_by_uid text references public.app_users(firebase_uid),
  approved_at timestamptz,
  started_at timestamptz,
  finished_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists codex_ai_agent_tool_calls_run_idx
  on public.codex_ai_agent_tool_calls(run_id,created_at);

alter table public.codex_ai_agent_run_approvals enable row level security;
alter table public.codex_ai_agent_tool_calls enable row level security;

drop policy if exists codex_ai_runs_insert on public.codex_ai_agent_runs;
create policy codex_ai_runs_insert on public.codex_ai_agent_runs
for insert to authenticated
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('ai.view')
  and requested_by_uid = private.current_firebase_uid()
  and status in ('queued','awaiting_approval')
  and ((status = 'awaiting_approval') = approval_required)
  and started_at is null
  and finished_at is null
);

drop policy if exists codex_ai_run_approvals_read on public.codex_ai_agent_run_approvals;
create policy codex_ai_run_approvals_read on public.codex_ai_agent_run_approvals
for select to authenticated
using (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('ai.manage')
    or requested_by_uid = private.current_firebase_uid()
  )
);

drop policy if exists codex_ai_run_approvals_insert on public.codex_ai_agent_run_approvals;
create policy codex_ai_run_approvals_insert on public.codex_ai_agent_run_approvals
for insert to authenticated
with check (
  private.is_active_codex_account()
  and requested_by_uid = private.current_firebase_uid()
  and decision = 'pending'
  and reviewed_by_uid is null
  and reviewed_at is null
  and exists (
    select 1 from public.codex_ai_agent_runs r
     where r.id = run_id
       and r.requested_by_uid = private.current_firebase_uid()
       and r.status = 'awaiting_approval'
  )
);

drop policy if exists codex_ai_tool_calls_read on public.codex_ai_agent_tool_calls;
create policy codex_ai_tool_calls_read on public.codex_ai_agent_tool_calls
for select to authenticated
using (
  private.is_active_codex_account()
  and (
    private.has_codex_permission('ai.manage')
    or exists (
      select 1 from public.codex_ai_agent_runs r
       where r.id = run_id
         and r.requested_by_uid = private.current_firebase_uid()
    )
  )
);

grant select,insert on public.codex_ai_agent_run_approvals to authenticated;
grant select on public.codex_ai_agent_tool_calls to authenticated;

create or replace function public.request_codex_ai_agent_run(
  p_agent_id uuid,
  p_input_summary text
)
returns uuid
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_agent public.codex_ai_agents%rowtype;
  v_run_id uuid;
  v_requires_approval boolean;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.view') then
    raise exception 'Insufficient permissions to request an AI agent run'
      using errcode = '42501';
  end if;

  select * into v_agent
    from public.codex_ai_agents
   where id = p_agent_id
     and enabled = true;

  if not found then
    raise exception 'Enabled AI agent not found'
      using errcode = 'P0002';
  end if;

  if exists (
    select 1 from public.codex_ai_agent_tools t
     where t.agent_id = p_agent_id
       and t.enabled = true
       and not private.has_codex_permission(t.permission_key)
  ) then
    raise exception 'The current user lacks one or more permissions required by this agent'
      using errcode = '42501';
  end if;

  select
    v_agent.requires_approval_by_default
    or exists (
      select 1 from public.codex_ai_agent_tools t
       where t.agent_id = p_agent_id
         and t.enabled = true
         and (t.approval_required or t.risk_level in ('high','critical'))
    )
  into v_requires_approval;

  insert into public.codex_ai_agent_runs (
    agent_id, requested_by_uid, status, input_summary,
    approval_required, model_provider, model_name
  ) values (
    p_agent_id, v_uid,
    case when v_requires_approval then 'awaiting_approval' else 'queued' end,
    nullif(pg_catalog.btrim(p_input_summary), ''),
    v_requires_approval,
    v_agent.model_provider,
    v_agent.model_name
  )
  returning id into v_run_id;

  if v_requires_approval then
    insert into public.codex_ai_agent_run_approvals(run_id,requested_by_uid)
    values(v_run_id,v_uid);
  end if;

  return v_run_id;
end;
$function$;

revoke all on function public.request_codex_ai_agent_run(uuid,text) from public, anon;
grant execute on function public.request_codex_ai_agent_run(uuid,text) to authenticated;

create or replace function public.review_codex_ai_agent_run(
  p_run_id uuid,
  p_decision text,
  p_comment text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_uid text := private.current_firebase_uid();
  v_run public.codex_ai_agent_runs%rowtype;
  v_approval public.codex_ai_agent_run_approvals%rowtype;
begin
  if v_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('ai.manage') then
    raise exception 'Insufficient permissions to review AI agent runs'
      using errcode = '42501';
  end if;

  if p_decision is null or p_decision not in ('approved','rejected') then
    raise exception 'Invalid AI agent run decision'
      using errcode = '22023';
  end if;

  select * into v_run
    from public.codex_ai_agent_runs
   where id = p_run_id
   for update;

  if not found or v_run.status <> 'awaiting_approval' then
    raise exception 'AI agent run is not awaiting approval'
      using errcode = 'P0002';
  end if;

  select * into v_approval
    from public.codex_ai_agent_run_approvals
   where run_id = p_run_id
     and decision = 'pending'
   for update;

  if not found then
    raise exception 'Pending AI agent approval record not found'
      using errcode = 'P0002';
  end if;

  update public.codex_ai_agent_run_approvals
     set decision = p_decision,
         reviewed_by_uid = v_uid,
         review_comment = nullif(pg_catalog.btrim(p_comment), ''),
         reviewed_at = pg_catalog.now()
   where id = v_approval.id;

  update public.codex_ai_agent_runs
     set status = case when p_decision = 'approved' then 'queued' else 'cancelled' end,
         approved_by_uid = case when p_decision = 'approved' then v_uid else null end,
         approved_at = case when p_decision = 'approved' then pg_catalog.now() else null end,
         cancelled_at = case when p_decision = 'rejected' then pg_catalog.now() else null end
   where id = p_run_id;
end;
$function$;

revoke all on function public.review_codex_ai_agent_run(uuid,text,text) from public, anon;
grant execute on function public.review_codex_ai_agent_run(uuid,text,text) to authenticated;
