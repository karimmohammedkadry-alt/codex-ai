begin;
-- Avoid duplicate permissive SELECT policies while retaining separate mutation authorization.
drop policy if exists task_dependencies_manage on public.task_dependencies;
create policy task_dependencies_insert on public.task_dependencies for insert to authenticated
with check(private.is_active_codex_account() and private.has_codex_permission('tasks.manage'));
create policy task_dependencies_update on public.task_dependencies for update to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('tasks.manage'))
with check(private.is_active_codex_account() and private.has_codex_permission('tasks.manage'));
create policy task_dependencies_delete on public.task_dependencies for delete to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('tasks.manage'));

drop policy if exists codex_ai_agents_manage on public.codex_ai_agents;
create policy codex_ai_agents_insert on public.codex_ai_agents for insert to authenticated
with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage') and created_by_uid=private.current_firebase_uid());
create policy codex_ai_agents_update on public.codex_ai_agents for update to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('ai.manage'))
with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
create policy codex_ai_agents_delete on public.codex_ai_agents for delete to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));

drop policy if exists codex_ai_tools_manage on public.codex_ai_agent_tools;
create policy codex_ai_tools_insert on public.codex_ai_agent_tools for insert to authenticated
with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
create policy codex_ai_tools_update on public.codex_ai_agent_tools for update to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('ai.manage'))
with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
create policy codex_ai_tools_delete on public.codex_ai_agent_tools for delete to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));

drop policy if exists codex_ai_memory_manage on public.codex_ai_agent_memory;
create policy codex_ai_memory_insert on public.codex_ai_agent_memory for insert to authenticated
with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
create policy codex_ai_memory_update on public.codex_ai_agent_memory for update to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('ai.manage'))
with check(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));
create policy codex_ai_memory_delete on public.codex_ai_agent_memory for delete to authenticated
using(private.is_active_codex_account() and private.has_codex_permission('ai.manage'));

-- Preserve the existing approval-aware run creation contract.
drop policy if exists codex_ai_runs_insert on public.codex_ai_agent_runs;
create policy codex_ai_runs_insert on public.codex_ai_agent_runs for insert to authenticated
with check (
 private.is_active_codex_account()
 and private.has_codex_permission('ai.view')
 and requested_by_uid=private.current_firebase_uid()
 and status in ('queued','awaiting_approval')
 and (status='awaiting_approval') = approval_required
 and started_at is null
 and finished_at is null
);

create index if not exists contract_documents_contract_created_idx on public.contract_documents(contract_id,created_at desc);
create index if not exists contract_signature_events_signature_received_idx on public.contract_signature_events(signature_id,received_at desc);
create index if not exists codex_ai_agent_runs_agent_created_idx on public.codex_ai_agent_runs(agent_id,created_at desc);
create index if not exists codex_ai_agent_memory_source_run_idx on public.codex_ai_agent_memory(source_run_id);
create index if not exists codex_ai_agent_tools_permission_idx on public.codex_ai_agent_tools(permission_key);
create index if not exists codex_ai_agent_run_approvals_requested_by_idx on public.codex_ai_agent_run_approvals(requested_by_uid);
create index if not exists codex_ai_agent_run_approvals_reviewed_by_idx on public.codex_ai_agent_run_approvals(reviewed_by_uid);
create index if not exists codex_ai_agent_tool_calls_agent_tool_idx on public.codex_ai_agent_tool_calls(agent_tool_id);
create index if not exists codex_ai_agent_tool_calls_approved_by_idx on public.codex_ai_agent_tool_calls(approved_by_uid);
create index if not exists codex_ai_agent_tool_calls_permission_idx on public.codex_ai_agent_tool_calls(permission_key);
create index if not exists codex_ai_agent_tool_calls_requested_by_idx on public.codex_ai_agent_tool_calls(requested_by_uid);
commit;