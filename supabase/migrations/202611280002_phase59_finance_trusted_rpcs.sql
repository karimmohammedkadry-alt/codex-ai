-- Phase 59.2: trusted operational Finance write boundary.
-- This migration is authored for review on phase59/finance-backend only.
-- Do not apply to Production without a separately approved rollout.
begin;

-- Remove client-side write privileges. Reads remain subject to RLS.
revoke insert, update, delete on public.finance_transactions from anon, authenticated;
revoke insert, update, delete on public.finance_invoices from anon, authenticated;
revoke insert, update, delete on public.finance_invoice_items from anon, authenticated;
revoke insert, update, delete on public.finance_payments from anon, authenticated;
revoke insert, update, delete on public.finance_invoice_status_history from anon, authenticated;

-- Drop permissive write policies from the first draft. PostgreSQL OR-combines
-- permissive policies; leaving multiple overlapping UPDATE policies is unsafe.
drop policy if exists finance_transactions_insert_scope on public.finance_transactions;
drop policy if exists finance_transactions_update_scope on public.finance_transactions;
drop policy if exists finance_transactions_archive_scope on public.finance_transactions;
drop policy if exists finance_invoices_insert_scope on public.finance_invoices;
drop policy if exists finance_invoices_update_scope on public.finance_invoices;
drop policy if exists finance_invoice_items_write_scope on public.finance_invoice_items;
drop policy if exists finance_payments_insert_scope on public.finance_payments;

-- Owner and Admin read scope. Per-user permission remains mandatory.
drop policy if exists finance_accounts_read_scope on public.finance_accounts;
create policy finance_accounts_read_scope on public.finance_accounts
for select to authenticated using (
  public.has_codex_permission('finance.view_assigned')
  and (public.current_codex_role_key() = 'owner'
       or assigned_to_uid = public.current_firebase_uid())
);
drop policy if exists finance_categories_read on public.finance_categories;
create policy finance_categories_read on public.finance_categories
for select to authenticated using (
  public.has_codex_permission('finance.view_assigned')
);
drop policy if exists finance_transactions_read_scope on public.finance_transactions;
create policy finance_transactions_read_scope on public.finance_transactions
for select to authenticated using (
  public.has_codex_permission('finance.view_assigned')
  and (public.current_codex_role_key() = 'owner'
       or assigned_to_uid = public.current_firebase_uid())
);
drop policy if exists finance_invoices_read_scope on public.finance_invoices;
create policy finance_invoices_read_scope on public.finance_invoices
for select to authenticated using (
  public.has_codex_permission('finance.view_assigned')
  and (public.current_codex_role_key() = 'owner'
       or assigned_to_uid = public.current_firebase_uid())
);

-- Child records inherit the parent invoice's RLS scope.
drop policy if exists finance_invoice_items_read_scope on public.finance_invoice_items;
create policy finance_invoice_items_read_scope on public.finance_invoice_items
for select to authenticated using (
  exists (
    select 1 from public.finance_invoices i
    where i.id = invoice_id
      and public.has_codex_permission('finance.view_assigned')
      and (public.current_codex_role_key() = 'owner'
           or i.assigned_to_uid = public.current_firebase_uid())
  )
);
drop policy if exists finance_payments_read_scope on public.finance_payments;
create policy finance_payments_read_scope on public.finance_payments
for select to authenticated using (
  exists (
    select 1 from public.finance_invoices i
    where i.id = invoice_id
      and public.has_codex_permission('finance.view_assigned')
      and (public.current_codex_role_key() = 'owner'
           or i.assigned_to_uid = public.current_firebase_uid())
  )
);
drop policy if exists finance_invoice_history_read_scope on public.finance_invoice_status_history;
create policy finance_invoice_history_read_scope on public.finance_invoice_status_history
for select to authenticated using (
  exists (
    select 1 from public.finance_invoices i
    where i.id = invoice_id
      and public.has_codex_permission('finance.view_assigned')
      and (public.current_codex_role_key() = 'owner'
           or i.assigned_to_uid = public.current_firebase_uid())
  )
);

-- Yearly server-side invoice number allocation.
create sequence if not exists public.finance_invoice_number_seq;
revoke all on sequence public.finance_invoice_number_seq from public, anon, authenticated;

create or replace function public.finance_assert_actor(p_permission text)
returns text
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $$
declare v_uid text;
begin
  v_uid := public.current_firebase_uid();
  if v_uid is null or not public.has_codex_permission(p_permission) then
    raise exception 'Finance permission denied' using errcode = '42501';
  end if;
  return v_uid;
end
$$;
revoke all on function public.finance_assert_actor(text) from public, anon, authenticated;

create or replace function public.finance_create_transaction(
  p_transaction_kind text,
  p_amount numeric,
  p_currency_code text,
  p_effective_at timestamptz,
  p_account_id uuid,
  p_category_id uuid default null,
  p_description text default null,
  p_transfer_to_account_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid text;
  v_role text;
  v_account public.finance_accounts%rowtype;
  v_destination public.finance_accounts%rowtype;
  v_row public.finance_transactions%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.transaction.create');
  v_role := public.current_codex_role_key();
  if p_transaction_kind not in ('income','expense','transfer')
     or p_amount is null or p_amount <= 0
     or p_currency_code !~ '^[A-Z]{3}$'
     or p_effective_at is null then
    raise exception 'Invalid transaction input' using errcode = '22023';
  end if;

  select * into v_account from public.finance_accounts
   where id = p_account_id and is_active and archived_at is null
   for share;
  if not found then raise exception 'Source account unavailable' using errcode = '22023'; end if;
  if v_role <> 'owner' and v_account.assigned_to_uid <> v_uid then
    raise exception 'Account is outside assigned scope' using errcode = '42501';
  end if;
  if v_account.currency_code <> p_currency_code then
    raise exception 'Transaction currency must match account currency' using errcode = '22023';
  end if;

  if p_transaction_kind = 'transfer' then
    if p_transfer_to_account_id is null or p_transfer_to_account_id = p_account_id or p_category_id is not null then
      raise exception 'Invalid transfer destination/category' using errcode = '22023';
    end if;
    select * into v_destination from public.finance_accounts
     where id = p_transfer_to_account_id and is_active and archived_at is null
     for share;
    if not found or v_destination.currency_code <> p_currency_code then
      raise exception 'Destination account unavailable or currency mismatch' using errcode = '22023';
    end if;
    if v_role <> 'owner' and v_destination.assigned_to_uid <> v_uid then
      raise exception 'Destination account is outside assigned scope' using errcode = '42501';
    end if;
  else
    if p_transfer_to_account_id is not null then
      raise exception 'Only transfers may specify a destination account' using errcode = '22023';
    end if;
    if p_category_id is not null and not exists (
      select 1 from public.finance_categories c
      where c.id = p_category_id and c.is_active and c.transaction_kind = p_transaction_kind
    ) then raise exception 'Category is inactive or incompatible' using errcode = '22023'; end if;
  end if;

  insert into public.finance_transactions(
    transaction_kind, amount, currency_code, effective_at, account_id,
    transfer_to_account_id, category_id, assigned_to_uid, created_by_uid, description
  ) values (
    p_transaction_kind, p_amount, p_currency_code, p_effective_at, p_account_id,
    p_transfer_to_account_id, p_category_id,
    case when v_role = 'owner' then v_account.assigned_to_uid else v_uid end,
    v_uid, nullif(trim(p_description),'')
  ) returning * into v_row;
  return to_jsonb(v_row);
end
$$;

create or replace function public.finance_update_transaction(
  p_transaction_id uuid,
  p_transaction_kind text,
  p_amount numeric,
  p_currency_code text,
  p_effective_at timestamptz,
  p_account_id uuid,
  p_category_id uuid default null,
  p_description text default null,
  p_transfer_to_account_id uuid default null
) returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid text;
  v_role text;
  v_row public.finance_transactions%rowtype;
  v_account public.finance_accounts%rowtype;
  v_destination public.finance_accounts%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.transaction.update_assigned');
  v_role := public.current_codex_role_key();
  select * into v_row from public.finance_transactions
   where id = p_transaction_id and not is_archived
   for update;
  if not found then raise exception 'Transaction not found' using errcode = 'P0002'; end if;
  if v_role <> 'owner' and v_row.assigned_to_uid <> v_uid then
    raise exception 'Transaction outside assigned scope' using errcode = '42501';
  end if;
  if v_row.transaction_kind = 'transfer' or p_transaction_kind = 'transfer' then
    raise exception 'Transfers are immutable in this release; archive and recreate' using errcode = '22023';
  end if;
  if p_transaction_kind not in ('income','expense') or p_amount is null or p_amount <= 0
     or p_currency_code !~ '^[A-Z]{3}$' or p_effective_at is null then
    raise exception 'Invalid transaction input' using errcode = '22023';
  end if;
  select * into v_account from public.finance_accounts
   where id = p_account_id and is_active and archived_at is null;
  if not found or v_account.currency_code <> p_currency_code then
    raise exception 'Account unavailable or currency mismatch' using errcode = '22023';
  end if;
  if v_role <> 'owner' and v_account.assigned_to_uid <> v_uid then
    raise exception 'Account outside assigned scope' using errcode = '42501';
  end if;
  if p_category_id is not null and not exists (
    select 1 from public.finance_categories c
    where c.id = p_category_id and c.is_active and c.transaction_kind = p_transaction_kind
  ) then raise exception 'Category is inactive or incompatible' using errcode = '22023'; end if;

  update public.finance_transactions set
    transaction_kind = p_transaction_kind,
    amount = p_amount,
    currency_code = p_currency_code,
    effective_at = p_effective_at,
    account_id = p_account_id,
    category_id = p_category_id,
    description = nullif(trim(p_description),''),
    updated_at = now()
  where id = p_transaction_id;
end
$$;

create or replace function public.finance_archive_transaction(p_transaction_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare v_uid text; v_role text; v_row public.finance_transactions%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.transaction.archive_assigned');
  v_role := public.current_codex_role_key();
  select * into v_row from public.finance_transactions where id = p_transaction_id for update;
  if not found then raise exception 'Transaction not found' using errcode = 'P0002'; end if;
  if v_role <> 'owner' and v_row.assigned_to_uid <> v_uid then
    raise exception 'Transaction outside assigned scope' using errcode = '42501';
  end if;
  update public.finance_transactions set is_archived=true, archived_at=now(), updated_at=now()
   where id=p_transaction_id and not is_archived;
end
$$;

create or replace function public.finance_create_draft_invoice(
  p_due_date date,
  p_currency_code text,
  p_client_id uuid default null,
  p_items jsonb default '[]'::jsonb
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid text;
  v_role text;
  v_year text := to_char(current_date,'YYYY');
  v_number text;
  v_invoice public.finance_invoices%rowtype;
  v_item jsonb;
  v_subtotal numeric(20,4) := 0;
  v_qty numeric(20,4);
  v_price numeric(20,4);
  v_description text;
  v_client_name text;
begin
  v_uid := public.finance_assert_actor('finance.invoices.create');
  v_role := public.current_codex_role_key();
  if p_due_date is null or p_due_date < current_date or p_currency_code !~ '^[A-Z]{3}$'
     or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items)=0 then
    raise exception 'Invalid invoice input' using errcode = '22023';
  end if;
  if p_client_id is not null then
    select c.full_name into v_client_name from public.clients c where c.id=p_client_id and not c.is_archived;
    if not found then raise exception 'Client not found' using errcode = '22023'; end if;
  end if;
  v_number := 'INV-'||v_year||'-'||lpad(nextval('public.finance_invoice_number_seq')::text,6,'0');

  insert into public.finance_invoices(
    invoice_number,client_id,client_name_snapshot,issue_date,due_date,currency_code,
    subtotal,discount_total,tax_total,total,status,assigned_to_uid,created_by_uid
  ) values (
    v_number,p_client_id,v_client_name,current_date,p_due_date,p_currency_code,
    0,0,0,0,'draft',v_uid,v_uid
  ) returning * into v_invoice;

  for v_item in select value from jsonb_array_elements(p_items) loop
    v_description := nullif(trim(v_item->>'description'),'');
    if v_description is null then raise exception 'Invoice item description is required' using errcode='22023'; end if;
    v_qty := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;
    if v_qty <= 0 or v_price < 0 then raise exception 'Invalid invoice item quantity or price' using errcode='22023'; end if;
    insert into public.finance_invoice_items(invoice_id,description,quantity,unit_price,line_total)
    values(v_invoice.id,v_description,v_qty,v_price,round(v_qty*v_price,4));
    v_subtotal := v_subtotal + round(v_qty*v_price,4);
  end loop;

  update public.finance_invoices set subtotal=v_subtotal,total=v_subtotal,updated_at=now()
   where id=v_invoice.id returning * into v_invoice;
  return to_jsonb(v_invoice);
end
$$;

create or replace function public.finance_update_draft_invoice(
  p_invoice_id uuid,
  p_due_date date,
  p_currency_code text,
  p_client_id uuid,
  p_items jsonb
) returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid text;
  v_role text;
  v_invoice public.finance_invoices%rowtype;
  v_item jsonb;
  v_subtotal numeric(20,4):=0;
  v_qty numeric(20,4);
  v_price numeric(20,4);
  v_description text;
  v_client_name text;
begin
  v_uid := public.finance_assert_actor('finance.invoices.update_assigned');
  v_role := public.current_codex_role_key();
  select * into v_invoice from public.finance_invoices where id=p_invoice_id for update;
  if not found or v_invoice.status <> 'draft' then raise exception 'Draft invoice not found' using errcode='P0002'; end if;
  if v_role <> 'owner' and v_invoice.assigned_to_uid <> v_uid then raise exception 'Invoice outside assigned scope' using errcode='42501'; end if;
  if p_due_date < current_date or p_currency_code !~ '^[A-Z]{3}$'
     or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items)=0 then
    raise exception 'Invalid invoice input' using errcode='22023';
  end if;
  if p_client_id is not null then
    select c.full_name into v_client_name from public.clients c where c.id=p_client_id and not c.is_archived;
    if not found then raise exception 'Client not found' using errcode='22023'; end if;
  end if;
  delete from public.finance_invoice_items where invoice_id=p_invoice_id;
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_description := nullif(trim(v_item->>'description'),'');
    if v_description is null then raise exception 'Invoice item description is required' using errcode='22023'; end if;
    v_qty := (v_item->>'quantity')::numeric;
    v_price := (v_item->>'unit_price')::numeric;
    if v_qty <= 0 or v_price < 0 then raise exception 'Invalid invoice item quantity or price' using errcode='22023'; end if;
    insert into public.finance_invoice_items(invoice_id,description,quantity,unit_price,line_total)
    values(p_invoice_id,v_description,v_qty,v_price,round(v_qty*v_price,4));
    v_subtotal := v_subtotal + round(v_qty*v_price,4);
  end loop;
  update public.finance_invoices set due_date=p_due_date,currency_code=p_currency_code,
    client_id=p_client_id,client_name_snapshot=v_client_name,
    subtotal=v_subtotal,discount_total=0,tax_total=0,total=v_subtotal,updated_at=now()
  where id=p_invoice_id;
end
$$;

create or replace function public.finance_record_invoice_payment(
  p_invoice_id uuid,
  p_amount numeric,
  p_currency_code text,
  p_paid_at timestamptz,
  p_payment_method text,
  p_reference text default null
) returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid text;
  v_role text;
  v_invoice public.finance_invoices%rowtype;
  v_paid numeric(20,4);
  v_payment public.finance_payments%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.payments.record');
  v_role := public.current_codex_role_key();
  if p_amount is null or p_amount <= 0 or p_currency_code !~ '^[A-Z]{3}$'
     or p_paid_at is null or p_payment_method not in ('cash','bank_transfer','card','wallet','other') then
    raise exception 'Invalid payment input' using errcode='22023';
  end if;
  select * into v_invoice from public.finance_invoices where id=p_invoice_id for update;
  if not found then raise exception 'Invoice not found' using errcode='P0002'; end if;
  if v_role <> 'owner' and v_invoice.assigned_to_uid <> v_uid then
    raise exception 'Invoice outside assigned scope' using errcode='42501';
  end if;
  if v_invoice.status not in ('issued','partially_paid') then
    raise exception 'Invoice is not payable' using errcode='22023';
  end if;
  if p_currency_code <> v_invoice.currency_code then
    raise exception 'Payment currency mismatch' using errcode='22023';
  end if;
  select coalesce(sum(amount),0) into v_paid from public.finance_payments where invoice_id=p_invoice_id;
  if v_paid + p_amount > v_invoice.total then
    raise exception 'Payment exceeds outstanding invoice balance' using errcode='22023';
  end if;
  insert into public.finance_payments(invoice_id,amount,currency_code,paid_at,payment_method,recorded_by_uid,reference)
  values(p_invoice_id,p_amount,p_currency_code,p_paid_at,p_payment_method,v_uid,nullif(trim(p_reference),''))
  returning * into v_payment;
  update public.finance_invoices set status=case when v_paid+p_amount=v_invoice.total then 'paid' else 'partially_paid' end,
    updated_at=now() where id=p_invoice_id;
  return to_jsonb(v_payment);
end
$$;

-- Issue/cancel transitions are Owner-only. Drafts are not payable until issued.
create or replace function public.finance_issue_invoice(p_invoice_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare v_uid text; v_invoice public.finance_invoices%rowtype;
begin
  v_uid := public.finance_assert_actor('finance.invoices.issue');
  if public.current_codex_role_key() <> 'owner' then raise exception 'Owner approval required' using errcode='42501'; end if;
  select * into v_invoice from public.finance_invoices where id=p_invoice_id for update;
  if not found or v_invoice.status <> 'draft' or v_invoice.total <= 0 then raise exception 'Invalid draft invoice' using errcode='22023'; end if;
  update public.finance_invoices set status='issued',issued_at=now(),updated_at=now() where id=p_invoice_id;
end
$$;

create or replace function public.finance_cancel_invoice(p_invoice_id uuid)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare v_uid text; v_invoice public.finance_invoices%rowtype; v_paid numeric;
begin
  v_uid := public.finance_assert_actor('finance.invoices.cancel');
  if public.current_codex_role_key() <> 'owner' then raise exception 'Owner approval required' using errcode='42501'; end if;
  select * into v_invoice from public.finance_invoices where id=p_invoice_id for update;
  if not found or v_invoice.status not in ('draft','issued') then raise exception 'Invoice cannot be cancelled' using errcode='22023'; end if;
  select coalesce(sum(amount),0) into v_paid from public.finance_payments where invoice_id=p_invoice_id;
  if v_paid <> 0 then raise exception 'Paid invoices cannot be cancelled in Phase 59' using errcode='22023'; end if;
  update public.finance_invoices set status='cancelled',cancelled_at=now(),updated_at=now() where id=p_invoice_id;
end
$$;

-- Restrict RPC execution to authenticated callers. Every function derives actor UID
-- from auth context and checks effective permission inside the function.
revoke all on function public.finance_create_transaction(text,numeric,text,timestamptz,uuid,uuid,text,uuid) from public,anon;
revoke all on function public.finance_update_transaction(uuid,text,numeric,text,timestamptz,uuid,uuid,text,uuid) from public,anon;
revoke all on function public.finance_archive_transaction(uuid) from public,anon;
revoke all on function public.finance_create_draft_invoice(date,text,uuid,jsonb) from public,anon;
revoke all on function public.finance_update_draft_invoice(uuid,date,text,uuid,jsonb) from public,anon;
revoke all on function public.finance_record_invoice_payment(uuid,numeric,text,timestamptz,text,text) from public,anon;
revoke all on function public.finance_issue_invoice(uuid) from public,anon;
revoke all on function public.finance_cancel_invoice(uuid) from public,anon;

grant execute on function public.finance_create_transaction(text,numeric,text,timestamptz,uuid,uuid,text,uuid) to authenticated;
grant execute on function public.finance_update_transaction(uuid,text,numeric,text,timestamptz,uuid,uuid,text,uuid) to authenticated;
grant execute on function public.finance_archive_transaction(uuid) to authenticated;
grant execute on function public.finance_create_draft_invoice(date,text,uuid,jsonb) to authenticated;
grant execute on function public.finance_update_draft_invoice(uuid,date,text,uuid,jsonb) to authenticated;
grant execute on function public.finance_record_invoice_payment(uuid,numeric,text,timestamptz,text,text) to authenticated;
grant execute on function public.finance_issue_invoice(uuid) to authenticated;
grant execute on function public.finance_cancel_invoice(uuid) to authenticated;

comment on function public.finance_record_invoice_payment(uuid,numeric,text,timestamptz,text,text)
is 'Atomic payment write: locks invoice row, checks outstanding amount/currency, inserts payment and updates lifecycle state.';

commit;
