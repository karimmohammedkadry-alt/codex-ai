create table if not exists public.sales_activities (
  id uuid primary key default gen_random_uuid(),
  opportunity_id uuid not null references public.sales_opportunities(id) on delete cascade,
  client_id uuid not null references public.clients(id) on delete restrict,
  performed_by_uid text not null references public.app_users(firebase_uid) on delete restrict,
  activity_type text not null check (activity_type in ('call','whatsapp','email','meeting','note','follow_up')),
  title text not null check (length(btrim(title)) between 2 and 180),
  description text,
  outcome text,
  follow_up_at timestamptz,
  follow_up_status text not null default 'none' check (follow_up_status in ('none','pending','completed','cancelled')),
  occurred_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists sales_activities_opportunity_timeline_idx
  on public.sales_activities(opportunity_id, occurred_at desc);
create index if not exists sales_activities_client_timeline_idx
  on public.sales_activities(client_id, occurred_at desc);
create index if not exists sales_activities_follow_up_idx
  on public.sales_activities(follow_up_at)
  where follow_up_status = 'pending';

alter table public.sales_activities enable row level security;
revoke all on public.sales_activities from anon;
grant select, insert, update on public.sales_activities to authenticated;

drop policy if exists sales_activities_read on public.sales_activities;
create policy sales_activities_read on public.sales_activities
for select to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('sales.view')
  and exists (
    select 1 from public.sales_opportunities o
    where o.id = sales_activities.opportunity_id
      and (
        public.has_codex_permission('sales.manage')
        or o.owner_uid = public.current_firebase_uid()
        or o.created_by_uid = public.current_firebase_uid()
      )
  )
);

drop policy if exists sales_activities_insert on public.sales_activities;
create policy sales_activities_insert on public.sales_activities
for insert to authenticated
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('sales.view')
  and performed_by_uid = public.current_firebase_uid()
  and exists (
    select 1 from public.sales_opportunities o
    where o.id = sales_activities.opportunity_id
      and o.client_id = sales_activities.client_id
      and (
        public.has_codex_permission('sales.manage')
        or o.owner_uid = public.current_firebase_uid()
        or o.created_by_uid = public.current_firebase_uid()
      )
  )
);

drop policy if exists sales_activities_update on public.sales_activities;
create policy sales_activities_update on public.sales_activities
for update to authenticated
using (
  public.is_active_codex_user()
  and public.has_codex_permission('sales.view')
  and (
    public.has_codex_permission('sales.manage')
    or performed_by_uid = public.current_firebase_uid()
  )
  and exists (
    select 1 from public.sales_opportunities o
    where o.id = sales_activities.opportunity_id
      and (
        public.has_codex_permission('sales.manage')
        or o.owner_uid = public.current_firebase_uid()
        or o.created_by_uid = public.current_firebase_uid()
      )
  )
)
with check (
  public.is_active_codex_user()
  and public.has_codex_permission('sales.view')
  and (
    public.has_codex_permission('sales.manage')
    or performed_by_uid = public.current_firebase_uid()
  )
  and exists (
    select 1 from public.sales_opportunities o
    where o.id = sales_activities.opportunity_id
      and o.client_id = sales_activities.client_id
      and (
        public.has_codex_permission('sales.manage')
        or o.owner_uid = public.current_firebase_uid()
        or o.created_by_uid = public.current_firebase_uid()
      )
  )
);

drop trigger if exists codex_audit_sales_activities on public.sales_activities;
create trigger codex_audit_sales_activities
after insert or update or delete on public.sales_activities
for each row execute function public.capture_codex_audit_log();
