-- Payment evidence and audited reversal workflow.
-- Refund records never erase original payments. Invoice balances change only when a reversal is confirmed.

create table if not exists public.client_payment_receipts (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.client_payments(id) on delete cascade,
  file_name text not null check (length(btrim(file_name)) between 1 and 255),
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('application/pdf','image/jpeg','image/png')),
  file_size_bytes integer not null check (file_size_bytes between 1 and 10485760),
  uploaded_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now()
);

alter table public.client_payment_receipts enable row level security;

create policy client_payment_receipts_view
on public.client_payment_receipts for select to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.view')
  and exists (select 1 from public.client_payments p where p.id = payment_id)
);

create policy client_payment_receipts_insert
on public.client_payment_receipts for insert to authenticated
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and uploaded_by_uid = private.current_firebase_uid()
  and exists (select 1 from public.client_payments p where p.id = payment_id)
);

create policy client_payment_receipts_delete
on public.client_payment_receipts for delete to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
);

create table if not exists public.client_payment_reversals (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.client_payments(id) on delete restrict,
  invoice_id uuid not null references public.client_invoices(id) on delete restrict,
  amount numeric(14,2) not null check (amount > 0),
  currency text not null default 'EGP',
  reason text not null check (length(btrim(reason)) between 3 and 1000),
  reference text,
  status text not null default 'pending'
    check (status in ('pending','completed','rejected')),
  requested_by_uid text not null references public.app_users(firebase_uid),
  reviewed_by_uid text references public.app_users(firebase_uid),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists client_payment_reversals_payment_status_idx
  on public.client_payment_reversals(payment_id,status);
create index if not exists client_payment_reversals_invoice_created_idx
  on public.client_payment_reversals(invoice_id,created_at desc);

alter table public.client_payment_reversals enable row level security;

create policy client_payment_reversals_view
on public.client_payment_reversals for select to authenticated
using (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.view')
);

create policy client_payment_reversals_insert
on public.client_payment_reversals for insert to authenticated
with check (
  private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and requested_by_uid = private.current_firebase_uid()
  and status = 'pending'
  and reviewed_by_uid is null
  and reviewed_at is null
);

revoke update, delete on public.client_payment_reversals from anon, authenticated;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values (
  'codex-payment-receipts',
  'codex-payment-receipts',
  false,
  10485760,
  array['application/pdf','image/jpeg','image/png']::text[]
)
on conflict (id) do update
set public = false,
    file_size_limit = 10485760,
    allowed_mime_types = array['application/pdf','image/jpeg','image/png']::text[];

create policy codex_payment_receipts_storage_select
on storage.objects for select to authenticated
using (
  bucket_id = 'codex-payment-receipts'
  and private.is_active_codex_account()
  and private.has_codex_permission('finance.view')
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.client_payments p
    where p.id = ((storage.foldername(name))[1])::uuid
  )
);

create policy codex_payment_receipts_storage_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'codex-payment-receipts'
  and private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.client_payments p
    where p.id = ((storage.foldername(name))[1])::uuid
  )
);

create policy codex_payment_receipts_storage_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'codex-payment-receipts'
  and private.is_active_codex_account()
  and private.has_codex_permission('finance.manage')
  and (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  and exists (
    select 1 from public.client_payments p
    where p.id = ((storage.foldername(name))[1])::uuid
  )
);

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

  select * into v_payment
    from public.client_payments
   where id = p_payment_id
     and status = 'paid'
     and invoice_id is not null
   for update;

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

revoke all on function public.request_codex_payment_reversal(uuid,numeric,text,text) from public, anon;
grant execute on function public.request_codex_payment_reversal(uuid,numeric,text,text) to authenticated;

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

revoke all on function public.review_codex_payment_reversal(uuid,text) from public, anon;
grant execute on function public.review_codex_payment_reversal(uuid,text) to authenticated;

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
         and not (reversal_rpc and old.status = 'paid' and new.paid_amount = 0) then
        raise exception 'Only draft invoices or fully reversed paid invoices can be marked as sent';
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
