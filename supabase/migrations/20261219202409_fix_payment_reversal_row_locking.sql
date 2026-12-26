-- Serialize reversal reservations without requiring direct UPDATE privileges on immutable invoice-payment rows.

create or replace function public.request_codex_payment_reversal(
  p_payment_id uuid,
  p_amount numeric,
  p_reason text,
  p_reference text default null
)
returns uuid
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_payment public.client_payments%rowtype;
  v_reversal_id uuid;
  v_reserved numeric(14,2);
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage')
     or not private.has_codex_permission('finance.view') then
    raise exception 'Insufficient permissions to request a payment reversal'
      using errcode = '42501';
  end if;

  if p_payment_id is null or p_amount is null or p_amount <= 0
     or p_amount <> pg_catalog.round(p_amount,2)
     or nullif(pg_catalog.btrim(p_reason), '') is null then
    raise exception 'A valid payment, amount, and reason are required'
      using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_payment_id::text));

  select * into v_payment
    from public.client_payments
   where id = p_payment_id
     and status = 'paid'
     and invoice_id is not null;

  if not found then
    raise exception 'Paid invoice payment not found'
      using errcode = 'P0002';
  end if;

  perform 1 from public.client_invoices
   where id = v_payment.invoice_id
   for update;

  if not found then
    raise exception 'Invoice for payment was not found'
      using errcode = 'P0002';
  end if;

  select coalesce(sum(amount),0) into v_reserved
    from public.client_payment_reversals
   where payment_id = p_payment_id
     and status in ('pending','completed');

  if v_reserved + p_amount > v_payment.amount then
    raise exception 'Requested reversal exceeds the remaining unreversed payment amount'
      using errcode = '22023';
  end if;

  insert into public.client_payment_reversals (
    payment_id, invoice_id, amount, currency, reason, reference, requested_by_uid
  ) values (
    p_payment_id, v_payment.invoice_id, p_amount, v_payment.currency,
    pg_catalog.btrim(p_reason), nullif(pg_catalog.btrim(p_reference), ''), v_actor_uid
  )
  returning id into v_reversal_id;

  return v_reversal_id;
end;
$function$;

create or replace function public.review_codex_payment_reversal(
  p_reversal_id uuid,
  p_decision text
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_actor_uid text := private.current_firebase_uid();
  v_reversal public.client_payment_reversals%rowtype;
  v_payment public.client_payments%rowtype;
  v_invoice public.client_invoices%rowtype;
  v_new_paid numeric(14,2);
  v_new_status text;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage') then
    raise exception 'Insufficient permissions to review payment reversals'
      using errcode = '42501';
  end if;

  if p_decision is null or p_decision not in ('approved','rejected') then
    raise exception 'Invalid reversal decision'
      using errcode = '22023';
  end if;

  select * into v_reversal
    from public.client_payment_reversals
   where id = p_reversal_id
   for update;

  if not found or v_reversal.status <> 'pending' then
    raise exception 'Pending payment reversal not found'
      using errcode = 'P0002';
  end if;

  if p_decision = 'rejected' then
    update public.client_payment_reversals
       set status = 'rejected',
           reviewed_by_uid = v_actor_uid,
           reviewed_at = pg_catalog.now()
     where id = p_reversal_id;
    return;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(v_reversal.payment_id::text));

  select * into v_payment
    from public.client_payments
   where id = v_reversal.payment_id
   for update;

  select * into v_invoice
    from public.client_invoices
   where id = v_reversal.invoice_id
   for update;

  if not found or v_invoice.status = 'cancelled' then
    raise exception 'Invoice is unavailable for reversal'
      using errcode = '23514';
  end if;

  if v_invoice.paid_amount < v_reversal.amount then
    raise exception 'Invoice paid balance is smaller than the requested reversal'
      using errcode = '23514';
  end if;

  v_new_paid := v_invoice.paid_amount - v_reversal.amount;
  if v_new_paid <= 0 then
    v_new_paid := 0;
    v_new_status := case
      when v_invoice.due_date is not null and v_invoice.due_date < current_date then 'overdue'
      else 'sent'
    end;
  else
    v_new_status := 'partially_paid';
  end if;

  perform pg_catalog.set_config('codex.payment_reversal_rpc','on',true);

  update public.client_invoices
     set paid_amount = v_new_paid,
         status = v_new_status,
         updated_at = pg_catalog.now()
   where id = v_invoice.id;

  update public.client_payment_reversals
     set status = 'completed',
         reviewed_by_uid = v_actor_uid,
         reviewed_at = pg_catalog.now()
   where id = p_reversal_id;

  perform pg_catalog.set_config('codex.payment_reversal_rpc','off',true);
end;
$function$;

revoke all on function public.request_codex_payment_reversal(uuid,numeric,text,text) from public, anon;
grant execute on function public.request_codex_payment_reversal(uuid,numeric,text,text) to authenticated;
revoke all on function public.review_codex_payment_reversal(uuid,text) from public, anon;
grant execute on function public.review_codex_payment_reversal(uuid,text) to authenticated;
