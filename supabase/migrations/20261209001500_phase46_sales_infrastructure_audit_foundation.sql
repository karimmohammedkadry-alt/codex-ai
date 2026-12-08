-- Phase 46: sales workflow, infrastructure monitoring foundation, and audit coverage.
create table if not exists public.sales_opportunities (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.clients(id) on delete restrict,
  title text not null check (length(btrim(title)) between 2 and 180),
  stage text not null default 'lead' check (stage in ('lead','qualified','proposal','negotiation','won','lost')),
  amount numeric(14,2) not null default 0 check (amount >= 0),
  currency text not null default 'EGP' check (currency in ('EGP','USD','SAR')),
  probability integer not null default 10 check (probability between 0 and 100),
  expected_close_date date,
  owner_uid text references public.app_users(firebase_uid) on delete set null,
  source text,
  notes text,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists sales_opportunities_stage_idx on public.sales_opportunities(stage);
create index if not exists sales_opportunities_client_idx on public.sales_opportunities(client_id);
create index if not exists sales_opportunities_owner_idx on public.sales_opportunities(owner_uid);
create table if not exists public.sales_quotations (
  id uuid primary key default gen_random_uuid(),
  opportunity_id uuid references public.sales_opportunities(id) on delete set null,
  client_id uuid not null references public.clients(id) on delete restrict,
  quote_number text not null unique,
  status text not null default 'draft' check (status in ('draft','sent','accepted','rejected','expired')),
  currency text not null default 'EGP' check (currency in ('EGP','USD','SAR')),
  subtotal numeric(14,2) not null default 0 check (subtotal >= 0),
  discount_amount numeric(14,2) not null default 0 check (discount_amount >= 0),
  tax_amount numeric(14,2) not null default 0 check (tax_amount >= 0),
  total_amount numeric(14,2) not null default 0 check (total_amount >= 0),
  valid_until date,
  notes text,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists sales_quotations_client_idx on public.sales_quotations(client_id);
create index if not exists sales_quotations_opportunity_idx on public.sales_quotations(opportunity_id);
create table if not exists public.sales_quotation_items (
  id uuid primary key default gen_random_uuid(),
  quotation_id uuid not null references public.sales_quotations(id) on delete cascade,
  description text not null check (length(btrim(description)) between 1 and 500),
  quantity numeric(12,2) not null default 1 check (quantity > 0),
  unit_price numeric(14,2) not null default 0 check (unit_price >= 0),
  line_total numeric(14,2) generated always as (round(quantity * unit_price, 2)) stored,
  created_at timestamptz not null default now()
);
create index if not exists sales_quotation_items_quote_idx on public.sales_quotation_items(quotation_id);
create table if not exists public.infrastructure_monitors (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(btrim(name)) between 2 and 160),
  monitor_type text not null check (monitor_type in ('website','api','database','domain','ssl')),
  target_url text not null,
  expected_status integer,
  interval_minutes integer not null default 5 check (interval_minutes between 1 and 1440),
  is_active boolean not null default true,
  last_checked_at timestamptz,
  last_status text check (last_status in ('up','down','error','unknown')),
  last_response_ms integer check (last_response_ms is null or last_response_ms >= 0),
  last_error text,
  created_by_uid text not null references public.app_users(firebase_uid),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists infrastructure_monitors_active_idx on public.infrastructure_monitors(is_active);
create table if not exists public.infrastructure_checks (
  id uuid primary key default gen_random_uuid(),
  monitor_id uuid not null references public.infrastructure_monitors(id) on delete cascade,
  checked_at timestamptz not null default now(),
  status text not null check (status in ('up','down','error')),
  response_ms integer check (response_ms is null or response_ms >= 0),
  status_code integer,
  error_message text,
  details jsonb not null default '{}'::jsonb
);
create index if not exists infrastructure_checks_monitor_date_idx on public.infrastructure_checks(monitor_id, checked_at desc);
alter table public.sales_opportunities enable row level security;
alter table public.sales_quotations enable row level security;
alter table public.sales_quotation_items enable row level security;
alter table public.infrastructure_monitors enable row level security;
alter table public.infrastructure_checks enable row level security;
drop policy if exists sales_opportunities_read on public.sales_opportunities;
create policy sales_opportunities_read on public.sales_opportunities for select to authenticated using (public.is_active_codex_user() and public.has_codex_permission('sales.view'));
drop policy if exists sales_opportunities_manage on public.sales_opportunities;
create policy sales_opportunities_manage on public.sales_opportunities for all to authenticated using (public.is_active_codex_user() and public.has_codex_permission('sales.manage')) with check (public.is_active_codex_user() and public.has_codex_permission('sales.manage') and created_by_uid = public.current_firebase_uid());
drop policy if exists sales_quotations_read on public.sales_quotations;
create policy sales_quotations_read on public.sales_quotations for select to authenticated using (public.is_active_codex_user() and public.has_codex_permission('sales.view'));
drop policy if exists sales_quotations_manage on public.sales_quotations;
create policy sales_quotations_manage on public.sales_quotations for all to authenticated using (public.is_active_codex_user() and public.has_codex_permission('sales.manage')) with check (public.is_active_codex_user() and public.has_codex_permission('sales.manage') and created_by_uid = public.current_firebase_uid());
drop policy if exists sales_quotation_items_read on public.sales_quotation_items;
create policy sales_quotation_items_read on public.sales_quotation_items for select to authenticated using (public.is_active_codex_user() and public.has_codex_permission('sales.view'));
drop policy if exists sales_quotation_items_manage on public.sales_quotation_items;
create policy sales_quotation_items_manage on public.sales_quotation_items for all to authenticated using (public.is_active_codex_user() and public.has_codex_permission('sales.manage') and exists (select 1 from public.sales_quotations q where q.id = quotation_id)) with check (public.is_active_codex_user() and public.has_codex_permission('sales.manage') and exists (select 1 from public.sales_quotations q where q.id = quotation_id));
drop policy if exists infrastructure_monitors_read on public.infrastructure_monitors;
create policy infrastructure_monitors_read on public.infrastructure_monitors for select to authenticated using (public.is_active_codex_user() and public.has_codex_permission('infrastructure.view'));
drop policy if exists infrastructure_monitors_manage on public.infrastructure_monitors;
create policy infrastructure_monitors_manage on public.infrastructure_monitors for all to authenticated using (public.is_active_codex_user() and public.has_codex_permission('infrastructure.manage')) with check (public.is_active_codex_user() and public.has_codex_permission('infrastructure.manage') and created_by_uid = public.current_firebase_uid());
drop policy if exists infrastructure_checks_read on public.infrastructure_checks;
create policy infrastructure_checks_read on public.infrastructure_checks for select to authenticated using (public.is_active_codex_user() and public.has_codex_permission('infrastructure.view') and exists (select 1 from public.infrastructure_monitors m where m.id = monitor_id));
drop policy if exists infrastructure_checks_manage on public.infrastructure_checks;
create policy infrastructure_checks_manage on public.infrastructure_checks for all to authenticated using (public.is_active_codex_user() and public.has_codex_permission('infrastructure.manage') and exists (select 1 from public.infrastructure_monitors m where m.id = monitor_id)) with check (public.is_active_codex_user() and public.has_codex_permission('infrastructure.manage') and exists (select 1 from public.infrastructure_monitors m where m.id = monitor_id));
insert into public.permissions(permission_key, description) values ('sales.view','View sales opportunities and quotations'),('sales.manage','Manage sales opportunities and quotations'),('infrastructure.view','View infrastructure monitors and history'),('infrastructure.manage','Manage infrastructure monitors and checks') on conflict (permission_key) do update set description=excluded.description;
insert into public.role_permissions(role_key, permission_key, is_allowed) values ('owner','sales.view',true),('owner','sales.manage',true),('admin','sales.view',true),('admin','sales.manage',true),('member','sales.view',true),('member','sales.manage',false),('owner','infrastructure.view',true),('owner','infrastructure.manage',true),('admin','infrastructure.view',true),('admin','infrastructure.manage',false),('member','infrastructure.view',false),('member','infrastructure.manage',false) on conflict (role_key, permission_key) do update set is_allowed=excluded.is_allowed;
create or replace function public.capture_codex_audit_log() returns trigger language plpgsql security definer set search_path=public as $$
declare v_before jsonb; v_after jsonb; v_id text;
begin
 if tg_op='INSERT' then v_after:=to_jsonb(new); v_id:=v_after->>'id';
 elsif tg_op='UPDATE' then v_before:=to_jsonb(old); v_after:=to_jsonb(new); v_id:=coalesce(v_after->>'id',v_before->>'id');
 else v_before:=to_jsonb(old); v_id:=v_before->>'id'; end if;
 insert into public.audit_logs(actor_uid,action,entity_type,entity_id,before_data,after_data) values(public.current_firebase_uid(),lower(tg_op),tg_table_name,v_id,v_before,v_after);
 if tg_op='DELETE' then return old; end if; return new;
end; $$;
do $$ declare t text; begin foreach t in array array['clients','tasks','projects','client_contracts','client_payments','client_subscriptions','project_financials','operational_expenses','employee_targets','social_accounts','knowledge_articles','sales_opportunities','sales_quotations'] loop execute format('drop trigger if exists codex_audit_%I on public.%I',t,t); execute format('create trigger codex_audit_%I after insert or update or delete on public.%I for each row execute function public.capture_codex_audit_log()',t,t); end loop; end; $$;
