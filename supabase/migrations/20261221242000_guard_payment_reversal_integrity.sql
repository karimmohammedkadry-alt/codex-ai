-- Enforce payment-to-invoice identity and reversal amount integrity at the database boundary.
-- This protects both the RPC workflow and direct authenticated inserts allowed by RLS.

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
  elsif new.status <> 'pending'
     or new.reviewed_by_uid is not null
     or new.reviewed_at is not null then
    raise exception 'New payment reversals must start pending and unreviewed'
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

  if not found
     or v_payment.status <> 'paid'
     or v_payment.invoice_id is null
     or v_payment.invoice_id <> new.invoice_id then
    raise exception 'Reversal payment and invoice do not match a paid invoice payment'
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
     or v_invoice.currency is distinct from v_payment.currency
     or new.currency is distinct from v_payment.currency then
    raise exception 'Reversal invoice, client, and currency must match the original payment'
      using errcode = '23514';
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

drop trigger if exists codex_payment_reversal_integrity_guard
  on public.client_payment_reversals;
create trigger codex_payment_reversal_integrity_guard
before insert or update on public.client_payment_reversals
for each row
execute function private.guard_codex_payment_reversal_integrity();

do $verification$
begin
  if not exists (
    select 1
      from pg_catalog.pg_trigger t
      join pg_catalog.pg_class c on c.oid = t.tgrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where t.tgname = 'codex_payment_reversal_integrity_guard'
       and n.nspname = 'public'
       and c.relname = 'client_payment_reversals'
       and not t.tgisinternal
       and t.tgenabled = 'O'
  ) then
    raise exception 'Payment reversal integrity trigger is missing or disabled';
  end if;

  if pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_functiondef(
         'private.guard_codex_payment_reversal_integrity()'::pg_catalog.regprocedure
       )), 'v_payment.invoice_id <> new.invoice_id') = 0
     or pg_catalog.strpos(pg_catalog.lower(pg_catalog.pg_get_functiondef(
         'private.guard_codex_payment_reversal_integrity()'::pg_catalog.regprocedure
       )), 'v_reserved + new.amount > v_payment.amount') = 0 then
    raise exception 'Payment reversal integrity function is missing required guards';
  end if;
end;
$verification$;
