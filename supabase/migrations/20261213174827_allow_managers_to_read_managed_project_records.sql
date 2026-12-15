-- Management permissions must imply read access to the rows they manage.
-- This keeps manager-only custom permission sets usable without granting unrelated view scopes.
CREATE POLICY client_contracts_select_manager
ON public.client_contracts FOR SELECT TO authenticated
USING (private.is_active_codex_user() AND private.has_codex_permission('contracts.manage'::text));

CREATE POLICY contract_signatures_select_manager
ON public.contract_signatures FOR SELECT TO authenticated
USING (private.is_active_codex_user() AND private.has_codex_permission('signatures.manage'::text));

CREATE POLICY projects_select_manager
ON public.projects FOR SELECT TO authenticated
USING (private.is_active_codex_user() AND private.has_codex_permission('projects.manage'::text));

CREATE POLICY project_phases_select_manager
ON public.project_phases FOR SELECT TO authenticated
USING (private.is_active_codex_user() AND private.has_codex_permission('phases.manage'::text));

CREATE POLICY project_qa_cases_select_manager
ON public.project_qa_cases FOR SELECT TO authenticated
USING (private.is_active_codex_user() AND private.has_codex_permission('qa.manage'::text));

CREATE POLICY project_bugs_select_manager
ON public.project_bugs FOR SELECT TO authenticated
USING (private.is_active_codex_user() AND private.has_codex_permission('bugs.manage'::text));

CREATE POLICY project_deployments_select_manager
ON public.project_deployments FOR SELECT TO authenticated
USING (private.is_active_codex_user() AND private.has_codex_permission('deployments.manage'::text));
