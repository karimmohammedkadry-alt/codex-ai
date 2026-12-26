-- Keep sales RPCs under the caller's privileges so table grants and RLS remain active.
-- All four operations already have explicit permission checks and matching RLS policies.

ALTER FUNCTION public.update_codex_sales_opportunity(uuid, text, text) SECURITY INVOKER;
ALTER FUNCTION public.create_codex_sales_quotation(jsonb, jsonb) SECURITY INVOKER;
ALTER FUNCTION public.create_codex_invoice_from_quotation(uuid, jsonb) SECURITY INVOKER;
ALTER FUNCTION public.update_codex_sales_quotation_status(uuid, text) SECURITY INVOKER;
