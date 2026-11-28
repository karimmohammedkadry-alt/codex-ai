-- Phase 59.5: overdue invoice payment and cancellation lifecycle correction.
-- Branch-only migration. Do not apply to Production without explicit approval.
begin;

create or replace function public.finance_record_invoice_payment(
  p_invoice_id uuid,
  p_amount numeric,
  p_currency_code text,
  p_paid_at timestamptz,
  p_payment_method text,
  p_reference text default null
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid text;
  v_role text;
  v_invoice public.finance_invoices%rowtype;
  v_paid numeric(20,4);
  v_payment public.finance_payments%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.payments.record');
  v_role := public.current_codex_role_key();

  if p_amount is null or p_amount <= 0
     or p_currency_code !~ '^[A-Z]{3}$'
     or p_paid_at is null
     or p_payment_method not in ('cash','bank_transfer','card','wallet','other') then
    raise exception 'Invalid payment input' using errcode = '22023';
  end if;

  -- Serialize every payment attempt for the same invoice.
  select * into v_invoice
  from public.finance_invoices
  where id = p_invoice_id
  for update;

  if not found then
    raise exception 'Invoice not found' using errcode = 'P0002';
  end if;

  if v_role <> 'owner' and v_invoice.assigned_to_uid <> v_uid then
    raise exception 'Invoice outside assigned scope' using errcode = '42501';
  end if;

  if v_invoice.status not in ('issued','partially_paid','overdue') then
    raise exception 'Invoice is not payable' using errcode = '22023';
  end if;

  if p_currency_code <> v_invoice.currency_code then
    raise exception 'Payment currency mismatch' using errcode = '22023';
  end if;

  select coalesce(sum(amount),0)
    into v_paid
  from public.finance_payments
  where invoice_id = p_invoice_id;

  if v_paid + p_amount > v_invoice.total then
    raise exception 'Payment exceeds outstanding invoice balance' using errcode = '22023';
  end if;

  insert into public.finance_payments(
    invoice_id, amount, currency_code, paid_at, payment_method, recorded_by_uid, reference
  ) values (
    p_invoice_id, p_amount, p_currency_code, p_paid_at, p_payment_method,
    v_uid, nullif(trim(p_reference),'')
  )
  returning * into v_payment;

  update public.finance_invoices
  set status = case
        when v_paid + p_amount = v_invoice.total then 'paid'
        when v_invoice.due_date < current_date then 'overdue'
        else 'partially_paid'
      end,
      updated_at = now()
  where id = p_invoice_id;

  return to_jsonb(v_payment);
end
$$;

create or replace function public.finance_cancel_invoice(p_invoice_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid text;
  v_invoice public.finance_invoices%rowtype;
  v_paid numeric(20,4);
begin
  v_uid := public.finance_assert_actor('finance.invoices.cancel');

  if public.current_codex_role_key() <> 'owner' then
    raise exception 'Owner approval required' using errcode = '42501';
  end if;

  select * into v_invoice
  from public.finance_invoices
  where id = p_invoice_id
  for update;

  if not found or v_invoice.status not in ('draft','issued','overdue') then
    raise exception 'Invoice cannot be cancelled' using errcode = '22023';
  end if;

  select coalesce(sum(amount),0)
    into v_paid
  from public.finance_payments
  where invoice_id = p_invoice_id;

  if v_paid <> 0 then
    raise exception 'Paid invoices cannot be cancelled in Phase 59' using errcode = '22023';
  end if;

  update public.finance_invoices
  set status = 'cancelled',
      cancelled_at = now(),
      updated_at = now()
  where id = p_invoice_id;
end
$$;

revoke all on function public.finance_record_invoice_payment(uuid,numeric,text,timestamptz,text,text) from public, anon;
revoke all on function public.finance_cancel_invoice(uuid) from public, anon;
grant execute on function public.finance_record_invoice_payment(uuid,numeric,text,timestamptz,text,text) to authenticated;
grant execute on function public.finance_cancel_invoice(uuid) to authenticated;

comment on function public.finance_record_invoice_payment(uuid,numeric,text,timestamptz,text,text)
is 'Atomic payment write. Accepts issued, partially paid and overdue invoices; preserves overdue status until fully paid.';

commit;
