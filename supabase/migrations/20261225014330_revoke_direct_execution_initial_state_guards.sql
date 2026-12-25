-- These SECURITY DEFINER functions are trigger-only implementation details.
-- Do not expose them as callable RPCs to client or service roles.
revoke all on function private.guard_codex_sales_quotation_initial_state()
  from public, anon, authenticated, service_role;
revoke all on function private.guard_codex_invoice_initial_state()
  from public, anon, authenticated, service_role;
