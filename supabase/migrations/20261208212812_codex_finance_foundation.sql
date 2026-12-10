-- CODEX is a software house: operational finance, project economics, customer payments and recurring subscriptions.
insert into public.permissions(permission_key,description) values
('finance.view','عرض البيانات المالية ومؤشرات الإيرادات والتكاليف'),
('finance.manage','إدارة المدفوعات والمصروفات وتكاليف المشروعات'),
('subscriptions.view','عرض اشتراكات العملاء والخدمات المتكررة'),
('subscriptions.manage','إدارة اشتراكات العملاء وتجديداتها')
on conflict(permission_key) do update set description=excluded.description;

insert into public.role_permissions(role_key,permission_key,is_allowed)
select r.role_key,p.permission_key,false
from public.roles r cross join public.permissions p
where r.role_key in ('admin','member')
and p.permission_key in ('finance.view','finance.manage','subscriptions.view','subscriptions.manage')
on conflict(role_key,permission_key) do update set is_allowed=false;

create table if not exists public.project_financials (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null unique references public.projects(id) on delete cascade,
  contract_amount numeric(14,2) not null default 0 check(contract_amount>=0),
  estimated_cost numeric(14,2) not null default 0 check(estimated_cost>=0),
  actual_cost numeric(14,2) not null default 0 check(actual_cost>=0),
  currency text not null default 'EGP',
  payment_terms text,
  notes text,
  updated_by_uid text references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.project_financials enable row level security;
drop policy if exists project_financials_view on public.project_financials;
create policy project_financials_view on public.project_financials for select to authenticated
using(public.has_codex_permission('finance.view'));
drop policy if exists project_financials_manage on public.project_financials;
create policy project_financials_manage on public.project_financials for all to authenticated
using(public.has_codex_permission('finance.manage'))
with check(public.has_codex_permission('finance.manage'));
grant select,insert,update,delete on public.project_financials to authenticated;
revoke all on public.project_financials from anon;

create table if not exists public.client_payments (
  id uuid primary key default gen_random_uuid(),
  client_id uuid references public.clients(id) on delete set null,
  project_id uuid references public.projects(id) on delete set null,
  amount numeric(14,2) not null check(amount>0),
  currency text not null default 'EGP',
  payment_type text not null default 'other' check(payment_type in ('deposit','milestone','final','subscription','other')),
  milestone_name text,
  status text not null default 'pending' check(status in ('pending','paid','void')),
  due_date date,
  paid_at timestamptz,
  payment_method text check(payment_method in ('cash','bank_transfer','instapay','card','other')),
  reference text,
  notes text,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  check(client_id is not null or project_id is not null)
);
create index if not exists client_payments_status_due_idx on public.client_payments(status,due_date);
create index if not exists client_payments_project_idx on public.client_payments(project_id);
alter table public.client_payments enable row level security;
drop policy if exists client_payments_view on public.client_payments;
create policy client_payments_view on public.client_payments for select to authenticated
using(public.has_codex_permission('finance.view'));
drop policy if exists client_payments_manage on public.client_payments;
create policy client_payments_manage on public.client_payments for all to authenticated
using(public.has_codex_permission('finance.manage'))
with check(public.has_codex_permission('finance.manage'));
grant select,insert,update,delete on public.client_payments to authenticated;
revoke all on public.client_payments from anon;

create table if not exists public.client_subscriptions (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.clients(id) on delete cascade,
  service_name text not null,
  description text,
  amount numeric(14,2) not null check(amount>0),
  currency text not null default 'EGP',
  billing_interval text not null default 'monthly' check(billing_interval in ('monthly','quarterly','yearly')),
  start_date date not null default current_date,
  next_billing_date date not null,
  end_date date,
  status text not null default 'active' check(status in ('active','paused','cancelled','expired')),
  notes text,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(end_date is null or end_date>=start_date)
);
create index if not exists client_subscriptions_due_idx on public.client_subscriptions(status,next_billing_date);
alter table public.client_subscriptions enable row level security;
drop policy if exists client_subscriptions_view on public.client_subscriptions;
create policy client_subscriptions_view on public.client_subscriptions for select to authenticated
using(public.has_codex_permission('subscriptions.view'));
drop policy if exists client_subscriptions_manage on public.client_subscriptions;
create policy client_subscriptions_manage on public.client_subscriptions for all to authenticated
using(public.has_codex_permission('subscriptions.manage'))
with check(public.has_codex_permission('subscriptions.manage'));
grant select,insert,update,delete on public.client_subscriptions to authenticated;
revoke all on public.client_subscriptions from anon;

create table if not exists public.operational_expenses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text not null default 'other' check(category in ('software','hosting','marketing','equipment','transport','office','other')),
  amount numeric(14,2) not null check(amount>0),
  currency text not null default 'EGP',
  expense_date date not null default current_date,
  payment_method text check(payment_method in ('cash','bank_transfer','instapay','card','other')),
  reference text,
  notes text,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now()
);
create index if not exists operational_expenses_date_idx on public.operational_expenses(expense_date desc);
alter table public.operational_expenses enable row level security;
drop policy if exists operational_expenses_view on public.operational_expenses;
create policy operational_expenses_view on public.operational_expenses for select to authenticated
using(public.has_codex_permission('finance.view'));
drop policy if exists operational_expenses_manage on public.operational_expenses;
create policy operational_expenses_manage on public.operational_expenses for all to authenticated
using(public.has_codex_permission('finance.manage'))
with check(public.has_codex_permission('finance.manage'));
grant select,insert,update,delete on public.operational_expenses to authenticated;
revoke all on public.operational_expenses from anon;
