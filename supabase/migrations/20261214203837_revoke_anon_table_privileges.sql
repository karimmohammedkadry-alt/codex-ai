-- Remove unnecessary direct table privileges from the unauthenticated API role.
-- RLS is enabled on every table below and there are no anon/PUBLIC policies.
-- Keep authenticated grants unchanged; Social tables are intentionally out of scope.
REVOKE ALL PRIVILEGES ON TABLE
  public.client_invoice_items,
  public.client_invoices,
  public.employee_targets,
  public.excel_import_templates,
  public.infrastructure_checks,
  public.infrastructure_monitors,
  public.project_bugs,
  public.project_deployments,
  public.project_phases,
  public.project_qa_cases,
  public.sales_opportunities,
  public.sales_quotation_items,
  public.sales_quotations,
  public.task_attachments,
  public.weekly_owner_reports,
  public.whatsapp_employee_settings,
  public.whatsapp_message_logs,
  public.whatsapp_templates
FROM anon;
