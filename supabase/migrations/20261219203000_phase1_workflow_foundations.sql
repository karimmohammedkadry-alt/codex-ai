begin;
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
commit;