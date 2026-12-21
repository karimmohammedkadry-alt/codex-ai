-- Restrict generic finance updates to business fields, never audit identity.
-- RLS remains the authorization boundary; column grants prevent audit-field reassignment.

revoke update on table public.operational_expenses from public, anon, authenticated;
grant update (
  title,
  category,
  amount,
  currency,
  expense_date,
  payment_method,
  reference,
  notes
) on table public.operational_expenses to authenticated;

revoke update on table public.project_financials from public, anon, authenticated;
grant update (
  contract_amount,
  estimated_cost,
  actual_cost,
  currency,
  payment_terms,
  notes,
  project_id,
  updated_by_uid,
  updated_at
) on table public.project_financials to authenticated;

-- Keep immutable audit fields out of the generic authenticated UPDATE surface.
-- Existing RLS policies still require active finance managers for row updates.
