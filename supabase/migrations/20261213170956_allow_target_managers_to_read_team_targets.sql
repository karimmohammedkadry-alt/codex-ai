-- Ensure users who can manage employee targets can also read the team targets
-- they need to create, review, and manage. This is additive to the existing
-- employee/self and reports.view_all read policy.
CREATE POLICY employee_targets_select_manager
ON public.employee_targets
FOR SELECT
TO authenticated
USING (
  private.is_active_codex_user()
  AND private.has_codex_permission('targets.manage'::text)
);
