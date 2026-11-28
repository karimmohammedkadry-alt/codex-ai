-- Phase 59.7: protect historical account/category ownership and transaction scope.
-- Branch-only migration. Do not apply to Production without explicit approval.
begin;

-- Keep each transaction assigned to the Admin who owns its source account.
-- Owner edits may move a transaction between accounts; the assignment follows
-- the selected account. Non-Owner callers must already match the account owner.
create or replace function public.finance_sync_transaction_assignment()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_account_assignee text;
begin
  select a.assigned_to_uid
    into v_account_assignee
  from public.finance_accounts a
  where a.id = new.account_id
    and a.is_active
    and a.archived_at is null;

  if v_account_assignee is null then
    raise exception 'Transaction account must be active' using errcode = '22023';
  end if;

  if public.current_codex_role_key() = 'owner' then
    new.assigned_to_uid := v_account_assignee;
  elsif new.assigned_to_uid is distinct from v_account_assignee then
    raise exception 'Transaction assignment must match its account assignment' using errcode = '42501';
  end if;

  return new;
end
$$;
revoke all on function public.finance_sync_transaction_assignment() from public, anon, authenticated;
drop trigger if exists finance_sync_transaction_assignment_trg on public.finance_transactions;
create trigger finance_sync_transaction_assignment_trg
before insert or update of account_id, assigned_to_uid
on public.finance_transactions
for each row execute function public.finance_sync_transaction_assignment();

-- Reassigning an account or changing its currency after it has financial
-- activity would split historical access and corrupt account-level reporting.
-- Archive the old account and create a new one instead.
create or replace function public.finance_guard_account_identity()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if (
    new.assigned_to_uid is distinct from old.assigned_to_uid
    or new.currency_code is distinct from old.currency_code
  ) and exists (
    select 1
    from public.finance_transactions t
    where t.account_id = old.id
       or t.transfer_to_account_id = old.id
  ) then
    raise exception 'Account assignment and currency cannot change after financial activity; archive and create a new account'
      using errcode = '23514';
  end if;
  return new;
end
$$;
revoke all on function public.finance_guard_account_identity() from public, anon, authenticated;
drop trigger if exists finance_guard_account_identity_trg on public.finance_accounts;
create trigger finance_guard_account_identity_trg
before update of assigned_to_uid, currency_code
on public.finance_accounts
for each row execute function public.finance_guard_account_identity();

-- A category's transaction kind is part of the historical transaction meaning.
-- Names and active state may change, but the kind cannot change once referenced.
create or replace function public.finance_guard_category_kind()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if new.transaction_kind is distinct from old.transaction_kind
     and exists (
       select 1
       from public.finance_transactions t
       where t.category_id = old.id
     ) then
    raise exception 'Category kind cannot change after it is used by a transaction'
      using errcode = '23514';
  end if;
  return new;
end
$$;
revoke all on function public.finance_guard_category_kind() from public, anon, authenticated;
drop trigger if exists finance_guard_category_kind_trg on public.finance_categories;
create trigger finance_guard_category_kind_trg
before update of transaction_kind
on public.finance_categories
for each row execute function public.finance_guard_category_kind();

commit;
