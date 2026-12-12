-- Harden remaining SECURITY DEFINER routines against search_path shadowing.
-- Keep the schemas each routine actually uses, put pg_catalog first and pg_temp last.
ALTER FUNCTION public.capture_codex_automation_event()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.guard_codex_owner_integrity()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.guard_task_update_fields()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.is_codex_admin_or_manager()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.log_client_export(text, integer, jsonb)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.mark_overdue_client_invoices()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.notify_overdue_invoice_transition()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.process_codex_automation_event(text, jsonb, text)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.write_audit_log()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.verify_codex_infrastructure_cron_secret(text)
  SET search_path = pg_catalog, public, vault, pg_temp;
