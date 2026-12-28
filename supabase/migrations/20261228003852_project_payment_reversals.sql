begin;

-- Extend the existing audited reversal ledger to cover standalone project payments.
-- Existing invoice reversals remain invoice-scoped; new project reversals are project-scoped.
alter table public.client_payment_reversals
  alter column invoice_id drop not null,
  add column if not exists project_id uuid references public.projects(id) on delete restrict,
  add column if not exists request_key uuid;

create unique index if not exists client_payment_reversals_request_key_uidx
  on public.client_payment_reversals(request_key)
  where request_key is not null;

alter table public.client_payment_reversals
  add constraint client_payment_reversals_exactly_one_target_check
  check (
    (invoice_id is not null and project_id is null)
    or
    (invoice_id is null and project_id is not null)
  );

create index if not exists client_payment_reversals_project_created_idx
  on public.client_payment_reversals(project_id, created_at desc)
  where project_id is not null;

create or replace function private.guard_codex_payment_reversal_integrity()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_payment public.client_payments%rowtype;
  v_invoice public.client_invoices%rowtype;
  v_reserved numeric(14,2);
  v_exclude_id uuid := null;
  v_actor_uid text := private.current_firebase_uid();
begin
  if tg_op = 'UPDATE' then
    v_exclude_id := old.id;
    if new.id is distinct from old.id
       or new.payment_id is distinct from old.payment_id
       or new.invoice_id is distinct from old.invoice_id
       or new.project_id is distinct from old.project_id
       or new.request_key is distinct from old.request_key
       or new.amount is distinct from old.amount
       or new.currency is distinct from old.currency
       or new.reason is distinct from old.reason
       or new.reference is distinct from old.reference
       or new.requested_by_uid is distinct from old.requested_by_uid then
      raise exception 'Payment reversal identity and request details are immutable'
        using errcode = '42501';
    end if;

    if old.status <> 'pending'
       or new.status not in ('completed', 'rejected')
       or new.reviewed_by_uid is null
       or new.reviewed_at is null then
      raise exception 'Only pending reversals can be reviewed'
        using errcode = '23514';
    end if;
  elsif new.request_key is null
     or new.status <> 'pending'
     or new.reviewed_by_uid is not null
     or new.reviewed_at is not null then
    raise exception 'New payment reversals must start pending and unreviewed'
      using errcode = '23514';
  end if;

  if ((new.invoice_id is not null and new.project_id is not null)
      or (new.invoice_id is null and new.project_id is null)) then
    raise exception 'A reversal must target exactly one invoice or project'
      using errcode = '23514';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(new.payment_id::text)
  );

  select *
    into v_payment
    from public.client_payments
   where id = new.payment_id
   for update;

  if not found or v_payment.status <> 'paid'
     or v_payment.currency is distinct from new.currency then
    raise exception 'Reversal must match a paid payment and its currency'
      using errcode = '23514';
  end if;

  if v_payment.invoice_id is not null then
    if new.invoice_id is distinct from v_payment.invoice_id
       or new.project_id is not null then
      raise exception 'Invoice payment reversal target does not match the original payment'
        using errcode = '23514';
    end if;

    select *
      into v_invoice
      from public.client_invoices
     where id = new.invoice_id
     for update;

    if not found
       or v_invoice.status = 'cancelled'
       or v_invoice.client_id is distinct from v_payment.client_id
       or v_invoice.project_id is distinct from v_payment.project_id
       or v_invoice.currency is distinct from v_payment.currency then
      raise exception 'Reversal invoice, client, and currency must match the original payment'
        using errcode = '23514';
    end if;
  else
    if v_payment.project_id is null
       or new.invoice_id is not null
       or new.project_id is distinct from v_payment.project_id
       or not exists (
         select 1 from public.projects p where p.id = new.project_id
       ) then
      raise exception 'Project payment reversal target does not match the original project payment'
        using errcode = '23514';
    end if;
  end if;

  if tg_op = 'INSERT' or new.status = 'completed' then
    select coalesce(sum(r.amount), 0)
      into v_reserved
      from public.client_payment_reversals r
     where r.payment_id = new.payment_id
       and r.status in ('pending', 'completed')
       and (v_exclude_id is null or r.id <> v_exclude_id);

    if v_reserved + new.amount > v_payment.amount then
      raise exception 'Total pending and completed reversals cannot exceed the original payment'
        using errcode = '23514';
    end if;
  end if;

  if tg_op = 'UPDATE' and v_actor_uid is not null
     and new.reviewed_by_uid is distinct from v_actor_uid then
    raise exception 'Reversal reviewer must match the authenticated actor'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

revoke all on function private.guard_codex_payment_reversal_integrity()
  from public, anon, authenticated;

drop function if exists public.request_codex_payment_reversal(uuid,numeric,text,text);

create or replace function public.request_codex_payment_reversal(
  p_payment_id uuid,
  p_amount numeric,
  p_reason text,
  p_request_key uuid,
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
  v_existing public.client_payment_reversals%rowtype;
begin
  if v_actor_uid is null
     or not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage')
     or not private.has_codex_permission('finance.view') then
    raise exception 'Insufficient permissions to request a payment reversal'
      using errcode = '42501';
  end if;

  if p_request_key is null
     or p_payment_id is null or p_amount is null or p_amount <= 0
     or p_amount <> pg_catalog.round(p_amount,2)
     or nullif(pg_catalog.btrim(p_reason), '') is null
     or pg_catalog.length(pg_catalog.btrim(p_reason)) < 3
     or pg_catalog.length(pg_catalog.btrim(p_reason)) > 1000 then
    raise exception 'A valid payment, amount, and reason are required'
      using errcode = '22023';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_request_key::text, 0)
  );

  select * into v_existing
    from public.client_payment_reversals
   where request_key = p_request_key;

  if found then
    if v_existing.payment_id is distinct from p_payment_id
       or v_existing.amount is distinct from p_amount
       or v_existing.reason is distinct from pg_catalog.btrim(p_reason)
       or v_existing.reference is distinct from nullif(pg_catalog.btrim(p_reference), '')
       or v_existing.requested_by_uid is distinct from v_actor_uid then
      raise exception 'Reversal request key was already used with different details'
        using errcode = '22023';
    end if;
    return v_existing.id;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(p_payment_id::text)
  );

  select * into v_payment
    from public.client_payments
   where id = p_payment_id
     and status = 'paid'
   for update;

  if not found then
    raise exception 'Paid payment not found'
      using errcode = 'P0002';
  end if;

  if v_payment.invoice_id is null then
    if v_payment.project_id is null then
      raise exception 'Only paid project payments or invoice payments can be reversed'
        using errcode = '23514';
    end if;
  else
    perform 1
      from public.client_invoices
     where id = v_payment.invoice_id
     for update;

    if not found then
      raise exception 'Invoice for payment was not found'
        using errcode = 'P0002';
    end if;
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
    payment_id, invoice_id, project_id, request_key, amount, currency, reason, reference, requested_by_uid
  ) values (
    p_payment_id,
    v_payment.invoice_id,
    case when v_payment.invoice_id is null then v_payment.project_id else null end,
    p_request_key,
    p_amount,
    v_payment.currency,
    pg_catalog.btrim(p_reason),
    nullif(pg_catalog.btrim(p_reference), ''),
    v_actor_uid
  )
  returning id into v_reversal_id;

  return v_reversal_id;
end;
$function$;

revoke all on function public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)
  from public, anon;
grant execute on function public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)
  to authenticated;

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

  if v_reversal.requested_by_uid is not distinct from v_actor_uid then
    raise exception 'The requester cannot review their own payment reversal'
      using errcode = '42501';
  end if;

  -- Match the trigger/request lock order to avoid payment-row/advisory-lock inversion.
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

    perform pg_catalog.set_config('codex.payment_reversal_rpc','off',true);
  else
    if v_payment.project_id is null
       or v_reversal.invoice_id is not null
       or v_reversal.project_id is distinct from v_payment.project_id
       or not exists (
         select 1 from public.projects p where p.id = v_payment.project_id
       ) then
      raise exception 'Project reversal target no longer matches the original payment'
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
begin
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.client_payment_reversals'::regclass
       and tgname = 'codex_payment_reversal_integrity_guard'
       and not tgisinternal
       and tgenabled = 'O'
  ) then
    raise exception 'Payment reversal integrity trigger is missing or disabled';
  end if;

  if not has_function_privilege('authenticated',
       'public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)', 'EXECUTE')
     or has_function_privilege('anon',
       'public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)', 'EXECUTE') then
    raise exception 'Payment reversal request grants are invalid';
  end if;

  if not has_function_privilege('authenticated',
       'public.review_codex_payment_reversal(uuid,text)', 'EXECUTE')
     or has_function_privilege('anon',
       'public.review_codex_payment_reversal(uuid,text)', 'EXECUTE') then
    raise exception 'Payment reversal review grants are invalid';
  end if;

  if (select prosecdef from pg_proc
       where oid='public.request_codex_payment_reversal(uuid,numeric,text,uuid,text)'::regprocedure) then
    raise exception 'Payment reversal request must remain SECURITY INVOKER';
  end if;

  if not (select prosecdef from pg_proc
       where oid='public.review_codex_payment_reversal(uuid,text)'::regprocedure) then
    raise exception 'Payment reversal review must remain SECURITY DEFINER';
  end if;
end;
$verification$;

commit;
