-- Permit a fully reversed invoice to return to its receivable state after an approved reversal.

create or replace function public.guard_client_invoice_status_transition()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
declare
  reversal_rpc boolean := coalesce(pg_catalog.current_setting('codex.payment_reversal_rpc', true), 'off') = 'on';
  payment_rpc boolean := coalesce(pg_catalog.current_setting('codex.payment_rpc', true), 'off') = 'on';
begin
  if new.paid_amount is distinct from old.paid_amount
     and not payment_rpc and not reversal_rpc then
    raise exception 'Invoice paid_amount can only be changed through payment or reversal RPCs'
      using errcode = '42501';
  end if;

  if new.status is distinct from old.status then
    if old.status = 'cancelled' then
      raise exception 'Cancelled invoices are final and cannot change status';
    end if;

    if old.status = 'paid'
       and not (reversal_rpc and new.paid_amount < old.paid_amount
                and new.status in ('sent','partially_paid','overdue')) then
      raise exception 'Paid invoices can only be reopened through a confirmed payment reversal';
    end if;

    if new.status = 'sent' then
      if old.status <> 'draft'
         and not (reversal_rpc
                  and old.status in ('paid','partially_paid','overdue')
                  and new.paid_amount = 0) then
        raise exception 'Only draft invoices or fully reversed invoices can be marked as sent';
      end if;
    elsif new.status = 'cancelled' then
      if old.paid_amount > 0 then
        raise exception 'An invoice with received payments cannot be cancelled before an audited reversal'
          using errcode = '23514';
      end if;
    elsif new.status = 'partially_paid' then
      if old.status not in ('sent','partially_paid','overdue')
         and not (reversal_rpc and old.status = 'paid') then
        raise exception 'A draft invoice cannot receive payments';
      end if;
      if new.paid_amount <= 0 or new.paid_amount >= new.total_amount then
        raise exception 'Partially paid status requires a positive remaining balance';
      end if;
    elsif new.status = 'paid' then
      if old.status not in ('sent','partially_paid','overdue') then
        raise exception 'A draft invoice cannot be marked as paid';
      end if;
      if new.paid_amount < new.total_amount then
        raise exception 'Invoice cannot be marked as paid before the full balance is received';
      end if;
    elsif new.status = 'overdue' then
      if old.status not in ('sent','partially_paid')
         and not (reversal_rpc and old.status = 'paid') then
        raise exception 'Only sent, partially paid, or reversed paid invoices can become overdue';
      end if;
      if new.due_date is null or new.due_date >= current_date or new.paid_amount >= new.total_amount then
        raise exception 'Invoice is not eligible for overdue status';
      end if;
    else
      raise exception 'Unsupported invoice status transition';
    end if;
  end if;

  return new;
end;
$function$;
