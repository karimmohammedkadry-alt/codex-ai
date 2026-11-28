-- Phase 59.6: RLS-scoped invoice collection reporting.
-- Branch-only migration. Do not apply to Production without explicit approval.
begin;

-- Derive overdue state at read time so unpaid issued invoices become overdue
-- without a background job or mutating their audit history. Payment totals are
-- read under the caller's RLS policies and never combine currencies.
create or replace view public.finance_invoice_reporting
with (security_invoker = true)
as
select
  i.id,
  i.invoice_number,
  i.client_id,
  i.client_name_snapshot,
  i.issue_date,
  i.due_date,
  i.currency_code,
  i.subtotal,
  i.discount_total,
  i.tax_total,
  i.total,
  i.status,
  case
    when i.status in ('issued','partially_paid') and i.due_date < current_date then 'overdue'
    else i.status
  end as display_status,
  coalesce(payment_totals.paid_total, 0::numeric) as paid_total,
  greatest(i.total - coalesce(payment_totals.paid_total, 0::numeric), 0::numeric) as outstanding_total,
  i.assigned_to_uid,
  i.created_by_uid
from public.finance_invoices i
left join lateral (
  select sum(p.amount) as paid_total
  from public.finance_payments p
  where p.invoice_id = i.id
) payment_totals on true;

revoke all on public.finance_invoice_reporting from public, anon, authenticated;
grant select on public.finance_invoice_reporting to authenticated;

commit;
