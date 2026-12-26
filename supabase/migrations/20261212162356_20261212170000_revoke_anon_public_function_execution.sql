-- Remove anonymous and inherited PUBLIC execution from public-schema routines.
-- Preserve explicit authenticated/service_role grants and all function bodies.
REVOKE EXECUTE ON FUNCTION public.create_employee_target_template(text,text,date,date) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.create_project_from_contract(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.execute_codex_ai_actions(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.guard_client_invoice_status_transition() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.guard_employee_attendance_self_update() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.guard_employee_target_actual_value() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.guard_employee_target_update() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.notify_task_assignee() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.record_client_invoice_payment(uuid,numeric,text,text,text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.reset_imported_lead_phone_verification() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.seed_project_lifecycle_phases() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.sync_employee_target_actual_value() FROM PUBLIC, anon;