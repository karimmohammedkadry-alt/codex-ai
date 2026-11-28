-- Phase 59 operational Finance schema groundwork.
-- REVIEW ONLY: this migration is not applied to any database.
begin;

insert into public.permissions(permission_key,description) values
 ('finance.view_assigned','عرض السجلات المالية المخصصة'),
 ('finance.transaction.create','إنشاء معاملات مالية'),
 ('finance.transaction.update_assigned','تعديل المعاملات المالية المخصصة'),
 ('finance.transaction.archive_assigned','أرشفة المعاملات المخصصة'),
 ('finance.accounts.manage','إدارة الحسابات المالية'),
 ('finance.categories.manage','إدارة التصنيفات المالية'),
 ('finance.invoices.create','إنشاء فواتير'),
 ('finance.invoices.update_assigned','تعديل الفواتير المخصصة'),
 ('finance.payments.record','تسجيل مدفوعات الفواتير'),
 ('finance.reports.view_assigned','عرض التقارير المالية ضمن النطاق'),
 ('finance.export_assigned','تصدير البيانات المالية ضمن النطاق')
on conflict(permission_key) do update set description=excluded.description;

insert into public.role_permissions(role_key,permission_key,is_allowed)
select r.role_key,p.permission_key,
 case when r.role_key='owner' then true
 when r.role_key='admin' then p.permission_key in (
 'finance.view_assigned','finance.transaction.create','finance.transaction.update_assigned',
 'finance.invoices.create','finance.invoices.update_assigned','finance.payments.record',
 'finance.reports.view_assigned')
 else false end
from public.roles r cross join public.permissions p
where p.permission_key like 'finance.%'
on conflict(role_key,permission_key) do update set is_allowed=excluded.is_allowed;

create table if not exists public.finance_accounts(
 id uuid primary key default gen_random_uuid(),
 name text not null check(length(trim(name))>0),
 account_kind text not null check(account_kind in ('cash','bank','wallet')),
 currency_code text not null check(currency_code ~ '^[A-Z]{3}$'),
 assigned_to_uid text not null references public.app_users(firebase_uid),
 is_active boolean not null default true,
 created_by_uid text not null references public.app_users(firebase_uid),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 archived_at timestamptz
);
create index if not exists finance_accounts_assignee_idx on public.finance_accounts(assigned_to_uid);

create table if not exists public.finance_categories(
 id uuid primary key default gen_random_uuid(),
 name text not null check(length(trim(name))>0),
 transaction_kind text not null check(transaction_kind in ('income','expense','transfer')),
 is_active boolean not null default true,
 created_by_uid text not null references public.app_users(firebase_uid),
 created_at timestamptz not null default now(),
 unique(name,transaction_kind)
);

create table if not exists public.finance_transactions(
 id uuid primary key default gen_random_uuid(),
 transaction_kind text not null check(transaction_kind in ('income','expense','transfer')),
 amount numeric(20,4) not null check(amount>0),
 currency_code text not null check(currency_code ~ '^[A-Z]{3}$'),
 effective_at timestamptz not null,
 account_id uuid not null references public.finance_accounts(id),
 transfer_to_account_id uuid references public.finance_accounts(id),
 category_id uuid references public.finance_categories(id),
 assigned_to_uid text not null references public.app_users(firebase_uid),
 created_by_uid text not null references public.app_users(firebase_uid),
 description text,
 is_archived boolean not null default false,
 archived_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check((transaction_kind='transfer' and transfer_to_account_id is not null and transfer_to_account_id<>account_id)
  or (transaction_kind<>'transfer' and transfer_to_account_id is null))
);
create index if not exists finance_transactions_assignee_date_idx on public.finance_transactions(assigned_to_uid,effective_at desc);
create index if not exists finance_transactions_account_idx on public.finance_transactions(account_id,effective_at desc);

create table if not exists public.finance_invoices(
 id uuid primary key default gen_random_uuid(),
 invoice_number text not null unique,
 client_id uuid references public.clients(id) on delete set null,
 client_name_snapshot text,
 issue_date date not null default current_date,
 due_date date not null,
 currency_code text not null check(currency_code ~ '^[A-Z]{3}$'),
 subtotal numeric(20,4) not null default 0 check(subtotal>=0),
 discount_total numeric(20,4) not null default 0 check(discount_total>=0),
 tax_total numeric(20,4) not null default 0 check(tax_total>=0),
 total numeric(20,4) not null default 0 check(total>=0),
 status text not null default 'draft' check(status in ('draft','issued','partially_paid','paid','overdue','cancelled')),
 assigned_to_uid text not null references public.app_users(firebase_uid),
 created_by_uid text not null references public.app_users(firebase_uid),
 issued_at timestamptz,
 cancelled_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(due_date>=issue_date)
);
create index if not exists finance_invoices_assignee_date_idx on public.finance_invoices(assigned_to_uid,issue_date desc);

create table if not exists public.finance_invoice_items(
 id uuid primary key default gen_random_uuid(),
 invoice_id uuid not null references public.finance_invoices(id) on delete cascade,
 description text not null check(length(trim(description))>0),
 quantity numeric(20,4) not null check(quantity>0),
 unit_price numeric(20,4) not null check(unit_price>=0),
 line_total numeric(20,4) not null check(line_total>=0),
 created_at timestamptz not null default now()
);
create index if not exists finance_invoice_items_invoice_idx on public.finance_invoice_items(invoice_id);

create table if not exists public.finance_payments(
 id uuid primary key default gen_random_uuid(),
 invoice_id uuid not null references public.finance_invoices(id),
 amount numeric(20,4) not null check(amount>0),
 currency_code text not null check(currency_code ~ '^[A-Z]{3}$'),
 paid_at timestamptz not null default now(),
 payment_method text not null check(payment_method in ('cash','bank_transfer','card','wallet','other')),
 recorded_by_uid text not null references public.app_users(firebase_uid),
 reference text,
 created_at timestamptz not null default now()
);
create index if not exists finance_payments_invoice_idx on public.finance_payments(invoice_id,paid_at desc);

create table if not exists public.finance_invoice_status_history(
 id uuid primary key default gen_random_uuid(),
 invoice_id uuid not null references public.finance_invoices(id) on delete cascade,
 old_status text,
 new_status text not null,
 changed_by_uid text not null references public.app_users(firebase_uid),
 change_reason text,
 changed_at timestamptz not null default now()
);

-- RLS is the authoritative enforcement; assignment must be checked on every parent.
alter table public.finance_accounts enable row level security;
alter table public.finance_categories enable row level security;
alter table public.finance_transactions enable row level security;
alter table public.finance_invoices enable row level security;
alter table public.finance_invoice_items enable row level security;
alter table public.finance_payments enable row level security;
alter table public.finance_invoice_status_history enable row level security;

create policy finance_accounts_read_scope on public.finance_accounts for select to authenticated
 using(public.has_codex_permission('finance.view_assigned') and
 (public.current_codex_role_key()='owner' or assigned_to_uid=public.current_firebase_uid()));
create policy finance_accounts_owner_manage on public.finance_accounts for all to authenticated
 using(public.current_codex_role_key()='owner') with check(public.current_codex_role_key()='owner');

create policy finance_categories_read on public.finance_categories for select to authenticated
 using(public.has_codex_permission('finance.view_assigned'));
create policy finance_categories_owner_manage on public.finance_categories for all to authenticated
 using(public.current_codex_role_key()='owner') with check(public.current_codex_role_key()='owner');

create policy finance_transactions_read_scope on public.finance_transactions for select to authenticated
 using(public.has_codex_permission('finance.view_assigned') and
 (public.current_codex_role_key()='owner' or assigned_to_uid=public.current_firebase_uid()));
create policy finance_transactions_insert_scope on public.finance_transactions for insert to authenticated
 with check(public.has_codex_permission('finance.transaction.create') and assigned_to_uid=public.current_firebase_uid()
 and created_by_uid=public.current_firebase_uid()
 and exists(select 1 from public.finance_accounts a where a.id=account_id and a.assigned_to_uid=public.current_firebase_uid() and a.is_active));
create policy finance_transactions_update_scope on public.finance_transactions for update to authenticated
 using(public.has_codex_permission('finance.transaction.update_assigned') and assigned_to_uid=public.current_firebase_uid() and not is_archived)
 with check(public.current_codex_role_key()='owner' or (assigned_to_uid=public.current_firebase_uid() and created_by_uid=public.current_firebase_uid()));
create policy finance_transactions_archive_scope on public.finance_transactions for update to authenticated
 using(public.has_codex_permission('finance.transaction.archive_assigned') and assigned_to_uid=public.current_firebase_uid())
 with check(public.current_codex_role_key()='owner' or assigned_to_uid=public.current_firebase_uid());

create policy finance_invoices_read_scope on public.finance_invoices for select to authenticated
 using(public.has_codex_permission('finance.view_assigned') and
 (public.current_codex_role_key()='owner' or assigned_to_uid=public.current_firebase_uid()));
create policy finance_invoices_insert_scope on public.finance_invoices for insert to authenticated
 with check(public.has_codex_permission('finance.invoices.create') and created_by_uid=public.current_firebase_uid()
 and (public.current_codex_role_key()='owner' or assigned_to_uid=public.current_firebase_uid()) and status='draft');
create policy finance_invoices_update_scope on public.finance_invoices for update to authenticated
 using(public.has_codex_permission('finance.invoices.update_assigned') and assigned_to_uid=public.current_firebase_uid() and status='draft')
 with check(public.current_codex_role_key()='owner' or (assigned_to_uid=public.current_firebase_uid() and created_by_uid=public.current_firebase_uid()));

create policy finance_invoice_items_read_scope on public.finance_invoice_items for select to authenticated
 using(exists(select 1 from public.finance_invoices i where i.id=invoice_id and public.has_codex_permission('finance.view_assigned')
 and (public.current_codex_role_key()='owner' or i.assigned_to_uid=public.current_firebase_uid())));
create policy finance_invoice_items_write_scope on public.finance_invoice_items for all to authenticated
 using(exists(select 1 from public.finance_invoices i where i.id=invoice_id and i.assigned_to_uid=public.current_firebase_uid()
 and i.status='draft' and public.has_codex_permission('finance.invoices.update_assigned')))
 with check(exists(select 1 from public.finance_invoices i where i.id=invoice_id and i.assigned_to_uid=public.current_firebase_uid()
 and i.status='draft' and public.has_codex_permission('finance.invoices.update_assigned')));

create policy finance_payments_read_scope on public.finance_payments for select to authenticated
 using(exists(select 1 from public.finance_invoices i where i.id=invoice_id and public.has_codex_permission('finance.view_assigned')
 and (public.current_codex_role_key()='owner' or i.assigned_to_uid=public.current_firebase_uid())));
create policy finance_payments_insert_scope on public.finance_payments for insert to authenticated
 with check(public.has_codex_permission('finance.payments.record') and recorded_by_uid=public.current_firebase_uid()
 and exists(select 1 from public.finance_invoices i where i.id=invoice_id and (public.current_codex_role_key()='owner' or i.assigned_to_uid=public.current_firebase_uid()) and i.status in ('issued','partially_paid')));

create policy finance_invoice_history_read_scope on public.finance_invoice_status_history for select to authenticated
 using(exists(select 1 from public.finance_invoices i where i.id=invoice_id and public.has_codex_permission('finance.view_assigned')
 and (public.current_codex_role_key()='owner' or i.assigned_to_uid=public.current_firebase_uid())));

-- Explicit API grants are separate from RLS; restrict write paths and keep the history table read-only.
grant select on public.finance_accounts,public.finance_categories,public.finance_transactions,public.finance_invoices,public.finance_invoice_items,public.finance_payments,public.finance_invoice_status_history to authenticated;
grant insert,update on public.finance_transactions,public.finance_invoices to authenticated;
grant insert,update,delete on public.finance_invoice_items to authenticated;
grant insert on public.finance_payments to authenticated;
revoke all on public.finance_invoice_status_history from anon,authenticated;

-- Record DB-side audit for finance mutations (excluding immutable identity fields).
create or replace function public.finance_audit_row() returns trigger
language plpgsql security definer set search_path=public as $$
declare v_id text;
begin
 v_id:=coalesce(to_jsonb(new)->>'id',to_jsonb(old)->>'id');
 insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data)
 values(public.current_firebase_uid(),lower(tg_op),'finance_'||tg_table_name,v_id,
 case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) else null end,
 case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) else null end);
 if tg_op='DELETE' then return old; else return new; end if;
end $$;
revoke all on function public.finance_audit_row() from public,anon,authenticated;
create trigger finance_accounts_audit after insert or update or delete on public.finance_accounts for each row execute function public.finance_audit_row();
create trigger finance_transactions_audit after insert or update or delete on public.finance_transactions for each row execute function public.finance_audit_row();
create trigger finance_invoices_audit after insert or update or delete on public.finance_invoices for each row execute function public.finance_audit_row();
create trigger finance_invoice_items_audit after insert or update or delete on public.finance_invoice_items for each row execute function public.finance_audit_row();
create trigger finance_payments_audit after insert or update or delete on public.finance_payments for each row execute function public.finance_audit_row();

create or replace function public.finance_invoice_status_audit() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if new.status is distinct from old.status then
  insert into public.finance_invoice_status_history(invoice_id,old_status,new_status,changed_by_uid)
  values(new.id,old.status,new.status,public.current_firebase_uid());
 end if;
 return new;
end $$;
revoke all on function public.finance_invoice_status_audit() from public,anon,authenticated;
create trigger finance_invoice_status_history_trg after update on public.finance_invoices for each row execute function public.finance_invoice_status_audit();

commit;
