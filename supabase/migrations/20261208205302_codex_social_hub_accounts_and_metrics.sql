-- CODEX Social Hub account registry and manually verified platform metrics.
create table if not exists public.social_accounts (
 id uuid primary key default gen_random_uuid(),
 platform text not null check(platform in ('facebook','instagram','tiktok','linkedin','youtube','other')),
 display_name text not null, handle text, profile_url text not null,
 contact_email text, contact_phone text, owner_uid text references public.app_users(firebase_uid),
 notes text, connection_status text not null default 'link_only' check(connection_status in ('link_only','oauth_connected','needs_attention')),
 is_active boolean not null default true, created_by_uid text not null references public.app_users(firebase_uid),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists social_accounts_platform_idx on public.social_accounts(platform,is_active);
alter table public.social_accounts enable row level security;
create table if not exists public.social_account_metrics (
 id uuid primary key default gen_random_uuid(), social_account_id uuid not null references public.social_accounts(id) on delete cascade,
 metric_date date not null, followers integer not null default 0 check(followers>=0), reach integer not null default 0 check(reach>=0),
 impressions integer not null default 0 check(impressions>=0), profile_visits integer not null default 0 check(profile_visits>=0),
 engagements integer not null default 0 check(engagements>=0), posts_published integer not null default 0 check(posts_published>=0),
 leads_generated integer not null default 0 check(leads_generated>=0), source text not null default 'manual' check(source in ('manual','platform_api')),
 notes text, recorded_by_uid text not null references public.app_users(firebase_uid), created_at timestamptz not null default now(),
 unique(social_account_id,metric_date)
);
alter table public.social_account_metrics enable row level security;
insert into public.permissions(permission_key,description) values ('social.view','عرض حسابات السوشيال ومؤشراتها'),('social.manage','إدارة حسابات السوشيال ومؤشراتها'),('reports.generate_weekly','إنشاء تقارير الأداء الأسبوعية') on conflict(permission_key) do nothing;
insert into public.role_permissions(role_key,permission_key,is_allowed) select r.role_key,p.permission_key,(r.role_key in ('owner','admin')) from public.roles r cross join public.permissions p where p.permission_key in ('social.view','social.manage','reports.generate_weekly') on conflict(role_key,permission_key) do nothing;
create policy social_accounts_select on public.social_accounts for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.view'));
create policy social_accounts_insert on public.social_accounts for insert to authenticated with check(public.is_active_codex_user() and public.has_codex_permission('social.manage') and created_by_uid=public.current_firebase_uid());
create policy social_accounts_update on public.social_accounts for update to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('social.manage'));
create policy social_accounts_delete on public.social_accounts for delete to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage'));
create policy social_metrics_select on public.social_account_metrics for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.view'));
create policy social_metrics_insert on public.social_account_metrics for insert to authenticated with check(public.is_active_codex_user() and public.has_codex_permission('social.manage') and recorded_by_uid=public.current_firebase_uid());
create policy social_metrics_update on public.social_account_metrics for update to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('social.manage'));
