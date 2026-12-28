-- Reconcile invoice lifecycle protection with audited payment reversals.
-- Normal payment RPCs may only increase paid_amount; reversal review may only
-- decrease it and must restore the status implied by the remaining balance.
-- All overdue decisions use Cairo's business date.

begin;

create or replace function public.guard_client_invoice_status_transition()
returns trigger
language plpgsql
set search_path to ''
as $function$
declare
  v_payment_rpc boolean :=
    coalesce(pg_catalog.current_setting('codex.payment_rpc', true), 'off') = 'on';
  v_reversal_rpc boolean :=
    coalesce(pg_catalog.current_setting('codex.payment_reversal_rpc', true), 'off') = 'on';
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
  v_expected_status text;
begin
  if v_payment_rpc and v_reversal_rpc then
    raise exception 'Conflicting invoice payment operation contexts'
      using errcode = '42501';
  end if;

  if new.paid_amount is distinct from old.paid_amount then
    if v_reversal_rpc then
      if new.paid_amount < 0 or new.paid_amount >= old.paid_amount then
        raise exception 'A reversal must reduce the recorded invoice paid amount'
          using errcode = '42501';
      end if;
    elsif v_payment_rpc then
      if new.paid_amount <= old.paid_amount
         or new.paid_amount > new.total_amount then
        raise exception 'A payment must increase the invoice paid amount without exceeding its total'
          using errcode = '42501';
      end if;
    else
      raise exception 'Invoice paid_amount can only change through the payment or audited reversal workflow'
        using errcode = '42501';
    end if;
  end if;

  if new.status is not distinct from old.status then
    return new;
  end if;

  if v_reversal_rpc then
    if old.status not in ('paid', 'partially_paid', 'overdue')
       or new.paid_amount is not distinct from old.paid_amount
       or new.paid_amount >= new.total_amount then
      raise exception 'The audited reversal does not represent a valid reduction of a collected invoice'
        using errcode = '23514';
    end if;

    if new.paid_amount = 0 then
      v_expected_status := case
        when new.due_date is not null
         and new.due_date < v_cairo_business_date then 'overdue'
        else 'sent'
      end;
    else
      v_expected_status := 'partially_paid';
    end if;

    if new.status is distinct from v_expected_status then
      raise exception 'Invoice status after reversal does not match its remaining paid balance'
        using errcode = '23514';
    end if;

    return new;
  end if;

  if old.status in ('paid', 'cancelled') then
    raise exception 'Paid or cancelled invoices are final outside the audited reversal workflow'
      using errcode = '23514';
  end if;

  if new.status = 'sent' then
    if old.status <> 'draft' then
      raise exception 'Only draft invoices can be marked as sent'
        using errcode = '23514';
    end if;
  elsif new.status = 'cancelled' then
    if old.paid_amount > 0 then
      raise exception 'An invoice with received payments cannot be cancelled before an audited reversal'
        using errcode = '23514';
    end if;
  elsif new.status = 'partially_paid' then
    if old.status not in ('sent', 'partially_paid', 'overdue') then
      raise exception 'A draft invoice cannot receive payments'
        using errcode = '23514';
    end if;
    if new.paid_amount <= 0 or new.paid_amount >= new.total_amount then
      raise exception 'Partially paid status requires a positive remaining balance'
        using errcode = '23514';
    end if;
  elsif new.status = 'paid' then
    if old.status not in ('sent', 'partially_paid', 'overdue') then
      raise exception 'A draft invoice cannot be marked as paid'
        using errcode = '23514';
    end if;
    if new.paid_amount < new.total_amount then
      raise exception 'Invoice cannot be marked as paid before the full balance is received'
        using errcode = '23514';
    end if;
  elsif new.status = 'overdue' then
    if old.status not in ('sent', 'partially_paid') then
      raise exception 'Only sent or partially paid invoices can become overdue'
        using errcode = '23514';
    end if;
    if new.due_date is null
       or new.due_date >= v_cairo_business_date
       or new.paid_amount >= new.total_amount then
      raise exception 'Invoice is not eligible for overdue status'
        using errcode = '23514';
    end if;
  else
    raise exception 'Unsupported invoice status transition'
      using errcode = '23514';
  end if;

  return new;
end;
$function$;

revoke all on function public.guard_client_invoice_status_transition()
  from public, anon, authenticated;

do $verification$
declare
  v_definition text;
begin
  if not exists (
    select 1
      from pg_catalog.pg_trigger t
      join pg_catalog.pg_class c on c.oid = t.tgrelid
     where t.tgname = 'client_invoice_status_guard'
       and t.tgrelid = 'public.client_invoices'::regclass
       and t.tgfoid = 'public.guard_client_invoice_status_transition()'::regprocedure
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Invoice status trigger is missing, disabled, or detached from its guard function';
  end if;

  select pg_catalog.pg_get_functiondef(
    'public.guard_client_invoice_status_transition()'::regprocedure
  ) into v_definition;

  if position('codex.payment_reversal_rpc' in v_definition) = 0
     or position('Africa/Cairo' in v_definition) = 0
     or position('new.paid_amount >= old.paid_amount' in v_definition) = 0 then
    raise exception 'Invoice status guard is missing audited reversal or Cairo-date checks';
  end if;
end;
$verification$;

commit;
