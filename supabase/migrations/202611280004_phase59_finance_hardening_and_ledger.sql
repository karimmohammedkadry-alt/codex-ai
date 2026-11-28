-- Phase 59.4: Finance hardening and reporting ledger.
-- Branch-only migration. Do not apply to Production without explicit approval.
begin;

-- Make Owner-only invoice lifecycle actions explicit in the permission catalogue.
insert into public.permissions(permission_key, description) values
  ('finance.invoices.issue', 'اعتماد وإصدار الفواتير'),
  ('finance.invoices.cancel', 'إلغاء الفواتير غير المدفوعة')
on conflict (permission_key) do update
set description = excluded.description;

insert into public.role_permissions(role_key, permission_key, is_allowed)
select r.role_key, p.permission_key, (r.role_key = 'owner')
from public.roles r
cross join public.permissions p
where p.permission_key in ('finance.invoices.issue', 'finance.invoices.cancel')
on conflict (role_key, permission_key) do update
set is_allowed = excluded.is_allowed;

-- All Finance reference-data writes must pass through the validated Owner RPCs.
drop policy if exists finance_accounts_owner_manage on public.finance_accounts;
drop policy if exists finance_categories_owner_manage on public.finance_categories;
revoke all privileges on table public.finance_accounts from public, anon, authenticated;
revoke all privileges on table public.finance_categories from public, anon, authenticated;
grant select on table public.finance_accounts, public.finance_categories to authenticated;

-- A transfer is one business event, but it must remain visible to the same
-- assigned Admin on both account legs. Cross-assignee transfers would otherwise
-- appear as an outflow to one Admin and an invisible inflow to another.
create or replace function public.finance_validate_transfer_scope()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_source_assignee text;
  v_destination_assignee text;
  v_source_currency text;
  v_destination_currency text;
begin
  if new.transaction_kind <> 'transfer' then
    return new;
  end if;

  select assigned_to_uid, currency_code
    into v_source_assignee, v_source_currency
  from public.finance_accounts
  where id = new.account_id and is_active and archived_at is null;

  select assigned_to_uid, currency_code
    into v_destination_assignee, v_destination_currency
  from public.finance_accounts
  where id = new.transfer_to_account_id and is_active and archived_at is null;

  if v_source_assignee is null or v_destination_assignee is null then
    raise exception 'Transfer accounts must both be active' using errcode = '22023';
  end if;

  if v_source_assignee is distinct from v_destination_assignee
     or new.assigned_to_uid is distinct from v_source_assignee then
    raise exception 'Transfer accounts must belong to the same assigned Admin' using errcode = '22023';
  end if;

  if v_source_currency is distinct from v_destination_currency
     or new.currency_code is distinct from v_source_currency then
    raise exception 'Transfer account currencies must match' using errcode = '22023';
  end if;

  return new;
end
$$;
revoke all on function public.finance_validate_transfer_scope() from public, anon, authenticated;
drop trigger if exists finance_validate_transfer_scope_trg on public.finance_transactions;
create trigger finance_validate_transfer_scope_trg
before insert or update of transaction_kind, account_id, transfer_to_account_id, assigned_to_uid, currency_code
on public.finance_transactions
for each row execute function public.finance_validate_transfer_scope();

-- Every invoice must contain at least one valid line item at transaction commit.
-- Deferred execution allows the trusted RPC to insert the header first and its
-- lines immediately afterward, while rejecting null/empty item arrays atomically.
create or replace function public.finance_require_invoice_items()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if not exists (
    select 1
    from public.finance_invoice_items item
    where item.invoice_id = new.id
  ) then
    raise exception 'An invoice must contain at least one line item' using errcode = '23514';
  end if;
  return null;
end
$$;
revoke all on function public.finance_require_invoice_items() from public, anon, authenticated;
drop trigger if exists finance_invoice_requires_items_trg on public.finance_invoices;
create constraint trigger finance_invoice_requires_items_trg
after insert or update on public.finance_invoices
deferrable initially deferred
for each row execute function public.finance_require_invoice_items();

-- Harden the existing audit trigger functions against search_path shadowing.
create or replace function public.finance_audit_row()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_id text;
begin
  v_id := coalesce(to_jsonb(new)->>'id', to_jsonb(old)->>'id');
  insert into public.audit_logs(actor_uid, action, entity_type, entity_id, before_data, after_data)
  values (
    public.current_firebase_uid(),
    lower(tg_op),
    'finance_' || tg_table_name,
    v_id,
    case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) else null end,
    case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) else null end
  );
  if tg_op = 'DELETE' then return old; end if;
  return new;
end
$$;
revoke all on function public.finance_audit_row() from public, anon, authenticated;

create or replace function public.finance_invoice_status_audit()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  if new.status is distinct from old.status then
    insert into public.finance_invoice_status_history(invoice_id, old_status, new_status, changed_by_uid)
    values (new.id, old.status, new.status, public.current_firebase_uid());
  end if;
  return new;
end
$$;
revoke all on function public.finance_invoice_status_audit() from public, anon, authenticated;

-- Categories are also reference data and must appear in the immutable audit trail.
drop trigger if exists finance_categories_audit on public.finance_categories;
create trigger finance_categories_audit
after insert or update or delete on public.finance_categories
for each row execute function public.finance_audit_row();

-- RLS remains the authority for the underlying transaction rows. This
-- security-invoker view expands a transfer into an outgoing and incoming leg,
-- so account-level balances and reports do not lose the destination inflow.
create or replace view public.finance_transaction_ledger
with (security_invoker = true)
as
  select
    t.id as transaction_id,
    t.account_id,
    t.assigned_to_uid,
    t.currency_code,
    t.effective_at,
    t.transaction_kind,
    'primary'::text as ledger_leg,
    case when t.transaction_kind = 'income' then t.amount else -t.amount end as signed_amount,
    t.description
  from public.finance_transactions t
  where not t.is_archived and t.transaction_kind in ('income','expense')

  union all

  select
    t.id as transaction_id,
    t.account_id,
    t.assigned_to_uid,
    t.currency_code,
    t.effective_at,
    t.transaction_kind,
    'transfer_out'::text as ledger_leg,
    -t.amount as signed_amount,
    t.description
  from public.finance_transactions t
  where not t.is_archived and t.transaction_kind = 'transfer'

  union all

  select
    t.id as transaction_id,
    t.transfer_to_account_id as account_id,
    t.assigned_to_uid,
    t.currency_code,
    t.effective_at,
    t.transaction_kind,
    'transfer_in'::text as ledger_leg,
    t.amount as signed_amount,
    t.description
  from public.finance_transactions t
  where not t.is_archived and t.transaction_kind = 'transfer';

revoke all on public.finance_transaction_ledger from public, anon, authenticated;
grant select on public.finance_transaction_ledger to authenticated;

commit;
