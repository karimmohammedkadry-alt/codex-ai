begin;

create or replace function private.guard_codex_project_payment_ledger()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  if tg_op = 'DELETE' then
    raise exception 'Payment ledger entries cannot be hard-deleted'
      using errcode = '23514';
  end if;

  if new.id is distinct from old.id
     or (to_jsonb(new) - 'status' - 'paid_at')
        is distinct from (to_jsonb(old) - 'status' - 'paid_at') then
    raise exception 'Payment details are immutable after creation; only pending payment status can be finalized'
      using errcode = '23514';
  end if;

  if old.status <> 'pending'
     or new.status not in ('paid','void')
     or new.status = old.status then
    raise exception 'Only pending project payments can transition to paid or void'
      using errcode = '23514';
  end if;

  if new.status = 'paid' and new.paid_at is null then
    raise exception 'A paid project payment must include its collection timestamp'
      using errcode = '23514';
  end if;

  if new.status = 'void' and new.paid_at is not null then
    raise exception 'A void project payment cannot have a collection timestamp'
      using errcode = '23514';
  end if;

  if not private.is_active_codex_account()
     or not private.has_codex_permission('finance.manage')
     or not private.has_codex_permission('finance.view') then
    raise exception 'Insufficient permissions to change project payment status'
      using errcode = '42501';
  end if;

  return new;
end;
$function$;

drop trigger if exists codex_project_payment_ledger_guard on public.client_payments;
create trigger codex_project_payment_ledger_guard
before update or delete on public.client_payments
for each row
when (old.invoice_id is null)
execute function private.guard_codex_project_payment_ledger();

drop policy if exists client_payments_delete on public.client_payments;
revoke delete on table public.client_payments from public, anon, authenticated;

revoke all on function private.guard_codex_project_payment_ledger() from public, anon, authenticated;

do $verification$
begin
  if has_table_privilege('authenticated', 'public.client_payments', 'DELETE') then
    raise exception 'Authenticated users must not hard-delete payment ledger entries';
  end if;

  if exists (
    select 1 from pg_policies
     where schemaname = 'public'
       and tablename = 'client_payments'
       and cmd = 'DELETE'
  ) then
    raise exception 'Payment ledger DELETE policy must not remain';
  end if;

  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.client_payments'::regclass
       and tgname = 'codex_project_payment_ledger_guard'
       and not tgisinternal
  ) then
    raise exception 'Project payment ledger guard is missing';
  end if;
end;
$verification$;

commit;
