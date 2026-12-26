-- Remove duplicate permissive SELECT paths while preserving manager and employee read scopes.
DROP POLICY IF EXISTS attendance_schedule_days_manage ON public.attendance_schedule_days;
CREATE POLICY attendance_schedule_days_insert_manage ON public.attendance_schedule_days FOR INSERT TO authenticated WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));
CREATE POLICY attendance_schedule_days_update_manage ON public.attendance_schedule_days FOR UPDATE TO authenticated USING (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage')) WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));
CREATE POLICY attendance_schedule_days_delete_manage ON public.attendance_schedule_days FOR DELETE TO authenticated USING (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));

DROP POLICY IF EXISTS attendance_shift_assignments_manage ON public.attendance_shift_assignments;
CREATE POLICY attendance_shift_assignments_insert_manage ON public.attendance_shift_assignments FOR INSERT TO authenticated WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));
CREATE POLICY attendance_shift_assignments_update_manage ON public.attendance_shift_assignments FOR UPDATE TO authenticated USING (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage')) WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));
CREATE POLICY attendance_shift_assignments_delete_manage ON public.attendance_shift_assignments FOR DELETE TO authenticated USING (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));

DROP POLICY IF EXISTS attendance_shifts_manage ON public.attendance_shifts;
CREATE POLICY attendance_shifts_insert_manage ON public.attendance_shifts FOR INSERT TO authenticated WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));
CREATE POLICY attendance_shifts_update_manage ON public.attendance_shifts FOR UPDATE TO authenticated USING (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage')) WITH CHECK (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));
CREATE POLICY attendance_shifts_delete_manage ON public.attendance_shifts FOR DELETE TO authenticated USING (private.is_active_codex_account() AND private.has_codex_permission('attendance.manage'));

CREATE INDEX IF NOT EXISTS idx_attendance_schedule_days_assignment_id ON public.attendance_schedule_days(assignment_id);
CREATE INDEX IF NOT EXISTS idx_attendance_schedule_days_created_by_uid ON public.attendance_schedule_days(created_by_uid);
CREATE INDEX IF NOT EXISTS idx_attendance_schedule_days_finalized_by_uid ON public.attendance_schedule_days(finalized_by_uid);
CREATE INDEX IF NOT EXISTS idx_attendance_schedule_days_shift_id ON public.attendance_schedule_days(shift_id);
CREATE INDEX IF NOT EXISTS idx_attendance_schedule_days_updated_by_uid ON public.attendance_schedule_days(updated_by_uid);
CREATE INDEX IF NOT EXISTS idx_attendance_shift_assignments_created_by_uid ON public.attendance_shift_assignments(created_by_uid);
CREATE INDEX IF NOT EXISTS idx_attendance_shift_assignments_updated_by_uid ON public.attendance_shift_assignments(updated_by_uid);
CREATE INDEX IF NOT EXISTS idx_attendance_shifts_created_by_uid ON public.attendance_shifts(created_by_uid);
CREATE INDEX IF NOT EXISTS idx_attendance_shifts_updated_by_uid ON public.attendance_shifts(updated_by_uid);
CREATE INDEX IF NOT EXISTS idx_client_payment_receipts_payment_id ON public.client_payment_receipts(payment_id);
CREATE INDEX IF NOT EXISTS idx_client_payment_receipts_uploaded_by_uid ON public.client_payment_receipts(uploaded_by_uid);
CREATE INDEX IF NOT EXISTS idx_client_payment_reversals_requested_by_uid ON public.client_payment_reversals(requested_by_uid);
CREATE INDEX IF NOT EXISTS idx_client_payment_reversals_reviewed_by_uid ON public.client_payment_reversals(reviewed_by_uid);
CREATE INDEX IF NOT EXISTS idx_codex_ai_agent_runs_approved_by_uid ON public.codex_ai_agent_runs(approved_by_uid);
CREATE INDEX IF NOT EXISTS idx_department_permissions_permission_key ON public.department_permissions(permission_key);
CREATE INDEX IF NOT EXISTS idx_permission_template_items_permission_key ON public.permission_template_items(permission_key);
CREATE INDEX IF NOT EXISTS idx_permission_templates_created_by ON public.permission_templates(created_by);
CREATE INDEX IF NOT EXISTS idx_permission_templates_updated_by ON public.permission_templates(updated_by);
CREATE INDEX IF NOT EXISTS idx_project_member_contributions_assigned_by_uid ON public.project_member_contributions(assigned_by_uid);
CREATE INDEX IF NOT EXISTS idx_user_permission_template_assignments_assigned_by ON public.user_permission_template_assignments(assigned_by);
