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

    if new.status='sent' then
      if old.status<>'draft' then
        raise exception 'Only draft invoices can be marked as sent';
      end if;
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
