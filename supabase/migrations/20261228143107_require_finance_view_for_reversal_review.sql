-- Keep the database authorization contract aligned with the finance UI:
-- reviewing a payment reversal requires both mutation and read permissions.

begin;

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
  v_cairo_business_date date :=
    pg_catalog.timezone('Africa/Cairo', pg_catalog.now())::date;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage')
     or not private.has_codex_permission('finance.view') then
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

  if v_reversal.requested_by_uid is not distinct from v_actor_uid then
    raise exception 'The requester cannot review their own payment reversal'
      using errcode = '42501';
  end if;

  -- Match the request/trigger lock order to avoid lock inversion.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(v_reversal.payment_id::text)
  );

  if p_decision = 'rejected' then
    update public.client_payment_reversals
       set status = 'rejected',
           reviewed_by_uid = v_actor_uid,
           reviewed_at = pg_catalog.now()
     where id = p_reversal_id;
    return;
  end if;

  select * into v_payment
    from public.client_payments
   where id = v_reversal.payment_id
   for update;

  if not found or v_payment.status <> 'paid'
     or v_payment.currency is distinct from v_reversal.currency then
    raise exception 'Original paid payment is unavailable for reversal'
      using errcode = '23514';
  end if;

  if v_payment.invoice_id is not null then
    if v_reversal.invoice_id is distinct from v_payment.invoice_id
       or v_reversal.project_id is not null then
      raise exception 'Invoice reversal target no longer matches the original payment'
        using errcode = '23514';
    end if;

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
        when v_invoice.due_date is not null
         and v_invoice.due_date < v_cairo_business_date then 'overdue'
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

    perform pg_catalog.set_config('codex.payment_reversal_rpc','off',true);
  else
    if v_payment.project_id is null
       or v_reversal.invoice_id is not null
       or v_reversal.project_id is distinct from v_payment.project_id
       or not exists (
         select 1 from public.projects p where p.id = v_payment.project_id
       ) then
      raise exception 'Project reversal target no longer matches the original project payment'
        using errcode = '23514';
    end if;
    -- Project collections have no invoice balance to mutate. The immutable
    -- payment remains intact; completed reversal entries reduce net collections.
  end if;

  update public.client_payment_reversals
     set status = 'completed',
         reviewed_by_uid = v_actor_uid,
         reviewed_at = pg_catalog.now()
   where id = p_reversal_id;
end;
$function$;

revoke all on function public.review_codex_payment_reversal(uuid,text)
  from public, anon;
grant execute on function public.review_codex_payment_reversal(uuid,text)
  to authenticated, service_role;

do $verification$
declare
  v_definition text;
begin
  select pg_catalog.pg_get_functiondef(
    'public.review_codex_payment_reversal(uuid,text)'::regprocedure
  ) into v_definition;

  if position('finance.manage' in v_definition) = 0
     or position('finance.view' in v_definition) = 0
     or position('requester cannot review their own' in v_definition) = 0
     or position('Africa/Cairo' in v_definition) = 0 then
    raise exception 'Payment reversal review is missing finance permissions, separation of duties, or Cairo-date handling';
  end if;

  if not (select prosecdef from pg_catalog.pg_proc
           where oid = 'public.review_codex_payment_reversal(uuid,text)'::regprocedure) then
    raise exception 'Payment reversal review must remain SECURITY DEFINER';
  end if;

  if has_function_privilege('anon',
       'public.review_codex_payment_reversal(uuid,text)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.review_codex_payment_reversal(uuid,text)', 'EXECUTE') then
    raise exception 'Payment reversal review grants are invalid';
  end if;
end;
$verification$;

commit;
