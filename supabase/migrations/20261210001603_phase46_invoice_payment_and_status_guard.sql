create or replace function public.guard_client_invoice_status_transition()
returns trigger
language plpgsql
security invoker
set search_path=public
as $$
begin
  if new.paid_amount is distinct from old.paid_amount
     and coalesce(current_setting('codex.payment_rpc',true),'off')<>'on' then
    raise exception 'Invoice paid_amount can only be changed through the payment recording function'
      using errcode='42501';
  end if;

  if new.status is distinct from old.status then
    if old.status in ('paid','cancelled') then
      raise exception 'Paid or cancelled invoices are final and cannot change status';
    end if;

    if new.status='sent' and old.status<>'draft' then
      raise exception 'Only draft invoices can be marked as sent';
    elsif new.status='cancelled' then
      null;
    elsif new.status='partially_paid' then
      if old.status not in ('sent','partially_paid','overdue') then
        raise exception 'A draft invoice cannot receive payments';
      end if;
      if new.paid_amount<=0 or new.paid_amount>=new.total_amount then
        raise exception 'Partially paid status requires a positive remaining balance';
      end if;
    elsif new.status='paid' then
      if old.status not in ('sent','partially_paid','overdue') then
        raise exception 'A draft invoice cannot be marked as paid';
      end if;
      if new.paid_amount<new.total_amount then
        raise exception 'Invoice cannot be marked as paid before the full balance is received';
      end if;
    elsif new.status='overdue' then
      if old.status not in ('sent','partially_paid') then
        raise exception 'Only sent or partially paid invoices can become overdue';
      end if;
      if new.due_date is null or new.due_date>=current_date or new.paid_amount>=new.total_amount then
        raise exception 'Invoice is not eligible for overdue status';
      end if;
    else
      raise exception 'Unsupported invoice status transition';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists client_invoice_status_guard on public.client_invoices;
create trigger client_invoice_status_guard
before update on public.client_invoices
for each row execute function public.guard_client_invoice_status_transition();

create or replace function public.record_client_invoice_payment(
 p_invoice_id uuid,
 p_amount numeric,
 p_payment_method text,
 p_reference text default null,
 p_notes text default null
)
returns uuid
language plpgsql
security invoker
set search_path=public
as $$
declare
 inv public.client_invoices%rowtype;
 v_uid text;
 v_payment_id uuid;
 v_new_paid numeric(14,2);
begin
 v_uid:=public.current_firebase_uid();
 if v_uid is null or not public.is_active_codex_user()
    or not public.has_codex_permission('finance.manage') then
   raise exception 'Insufficient permissions to record invoice payments' using errcode='42501';
 end if;
 if p_amount is null or p_amount<=0 then raise exception 'Payment amount must be greater than zero'; end if;
 if p_payment_method not in ('cash','bank_transfer','instapay','card','other') then raise exception 'Invalid payment method'; end if;

 select * into inv from public.client_invoices where id=p_invoice_id for update;
 if not found then raise exception 'Invoice not found'; end if;
 if inv.status not in ('sent','partially_paid','overdue') then
   raise exception 'Only sent, partially paid, or overdue invoices can receive payments';
 end if;
 if inv.total_amount-inv.paid_amount<p_amount then raise exception 'Payment exceeds remaining invoice balance'; end if;

 v_new_paid:=inv.paid_amount+p_amount;
 insert into public.client_payments(
   client_id,project_id,invoice_id,amount,currency,payment_type,status,paid_at,
   payment_method,reference,notes,created_by_uid
 )
 values(
   inv.client_id,inv.project_id,inv.id,p_amount,inv.currency,
   case when v_new_paid>=inv.total_amount then 'final' else 'milestone' end,
   'paid',now(),p_payment_method,nullif(p_reference,''),nullif(p_notes,''),v_uid
 )
 returning id into v_payment_id;

 perform set_config('codex.payment_rpc','on',true);
 update public.client_invoices
 set paid_amount=v_new_paid,
     status=case when v_new_paid>=total_amount then 'paid' else 'partially_paid' end,
     updated_at=now()
 where id=inv.id;
 perform set_config('codex.payment_rpc','off',true);
 return v_payment_id;
end;
$$;
grant execute on function public.record_client_invoice_payment(uuid,numeric,text,text,text) to authenticated;
