-- Consolidate duplicate permissive SELECT policies while preserving
-- the union of the original visibility predicates.
begin;
alter policy client_contracts_read on public.client_contracts
using (private.has_codex_permission('contracts.view') or (private.is_active_codex_user() and private.has_codex_permission('contracts.manage')));
drop policy client_contracts_select_manager on public.client_contracts;
alter policy client_subscriptions_view on public.client_subscriptions
using (private.has_codex_permission('subscriptions.view') or private.has_codex_permission('subscriptions.manage'));
drop policy client_subscriptions_select_manager on public.client_subscriptions;
alter policy contract_signatures_read on public.contract_signatures
using (private.has_codex_permission('signatures.view') or (private.is_active_codex_user() and private.has_codex_permission('signatures.manage')));
drop policy contract_signatures_select_manager on public.contract_signatures;
alter policy employee_targets_select on public.employee_targets
using ((private.is_active_codex_user() and (employee_uid = private.current_firebase_uid() or private.has_codex_permission('reports.view_all') or private.has_codex_permission('users.manage'))) or (private.is_active_codex_user() and private.has_codex_permission('targets.manage')));
drop policy employee_targets_select_manager on public.employee_targets;
alter policy project_bugs_select on public.project_bugs
using ((private.has_codex_permission('bugs.view') and exists (select 1 from public.projects p where p.id = project_bugs.project_id)) or (private.is_active_codex_user() and private.has_codex_permission('bugs.manage')));
drop policy project_bugs_select_manager on public.project_bugs;
alter policy project_deployments_select on public.project_deployments
using ((private.has_codex_permission('deployments.view') and exists (select 1 from public.projects p where p.id = project_deployments.project_id)) or (private.is_active_codex_user() and private.has_codex_permission('deployments.manage')));
drop policy project_deployments_select_manager on public.project_deployments;
alter policy project_phases_select on public.project_phases
using ((private.has_codex_permission('phases.view') and exists (select 1 from public.projects p where p.id = project_phases.project_id)) or (private.is_active_codex_user() and private.has_codex_permission('phases.manage')));
drop policy project_phases_select_manager on public.project_phases;
alter policy project_qa_cases_select on public.project_qa_cases
using ((private.has_codex_permission('qa.view') and exists (select 1 from public.projects p where p.id = project_qa_cases.project_id)) or (private.is_active_codex_user() and private.has_codex_permission('qa.manage')));
drop policy project_qa_cases_select_manager on public.project_qa_cases;
alter policy projects_select_permission on public.projects
using ((private.has_codex_permission('projects.view') and (private.has_codex_permission('projects.manage') or owner_uid = private.current_firebase_uid() or exists (select 1 from public.project_members pm where pm.project_id = projects.id and pm.employee_uid = private.current_firebase_uid()))) or (private.is_active_codex_user() and private.has_codex_permission('projects.manage')));
drop policy projects_select_manager on public.projects;
alter policy task_attachments_select on public.task_attachments
using ((private.is_active_codex_user() and exists (select 1 from public.tasks t where t.id = task_attachments.task_id and private.has_codex_permission('tasks.view') and (private.has_codex_permission('tasks.manage_team') or t.assigned_to_uid = private.current_firebase_uid() or t.created_by_uid = private.current_firebase_uid()))) or (private.is_active_codex_user() and exists (select 1 from public.tasks t where t.id = task_attachments.task_id and private.has_codex_permission('tasks.manage') and (private.has_codex_permission('tasks.manage_team') or t.assigned_to_uid = private.current_firebase_uid() or t.created_by_uid = private.current_firebase_uid()))));
drop policy task_attachments_select_manager on public.task_attachments;
alter policy tasks_select_permission on public.tasks
using ((private.has_codex_permission('tasks.view') and (private.has_codex_permission('tasks.manage_team') or assigned_to_uid = private.current_firebase_uid() or created_by_uid = private.current_firebase_uid())) or (private.is_active_codex_user() and private.has_codex_permission('tasks.manage') and (private.has_codex_permission('tasks.manage_team') or assigned_to_uid = private.current_firebase_uid() or created_by_uid = private.current_firebase_uid())));
drop policy tasks_select_manager on public.tasks;
commit;
