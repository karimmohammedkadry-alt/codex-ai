create table if not exists public.social_campaigns(
 id uuid primary key default gen_random_uuid(),
 name text not null check(length(btrim(name)) between 2 and 180),
 platform text not null check(platform in('facebook','instagram','tiktok','linkedin','youtube','other')),
 objective text not null default 'leads' check(objective in('awareness','engagement','traffic','leads','sales')),
 budget numeric(14,2) not null default 0 check(budget>=0),
 currency text not null default 'EGP' check(currency in('EGP','USD','SAR')),
 start_date date,end_date date,
 status text not null default 'draft' check(status in('draft','planned','active','paused','completed','cancelled')),
 target_audience text,notes text,
 created_by_uid text not null references public.app_users(firebase_uid) on delete restrict,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check(start_date is null or end_date is null or end_date>=start_date)
);
create table if not exists public.social_posts(
 id uuid primary key default gen_random_uuid(),
 social_account_id uuid references public.social_accounts(id) on delete set null,
 campaign_id uuid references public.social_campaigns(id) on delete set null,
 platform text not null check(platform in('facebook','instagram','tiktok','linkedin','youtube','other')),
 title text not null check(length(btrim(title)) between 2 and 180),
 caption text,content_type text not null default 'post' check(content_type in('reel','post','story','carousel','live','short','video')),
 status text not null default 'idea' check(status in('idea','draft','approved','scheduled','published','cancelled')),
 assigned_to_uid text references public.app_users(firebase_uid) on delete set null,
 scheduled_at timestamptz,published_at timestamptz,post_url text,
 created_by_uid text not null references public.app_users(firebase_uid) on delete restrict,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check(status<>'scheduled' or scheduled_at is not null)
);
create table if not exists public.social_campaign_metrics(
 id uuid primary key default gen_random_uuid(),
 campaign_id uuid not null references public.social_campaigns(id) on delete cascade,
 metric_date date not null,
 spend numeric(14,2) not null default 0 check(spend>=0),
 impressions integer not null default 0 check(impressions>=0),
 reach integer not null default 0 check(reach>=0),
 clicks integer not null default 0 check(clicks>=0),
 leads integer not null default 0 check(leads>=0),
 conversions integer not null default 0 check(conversions>=0),
 revenue numeric(14,2) not null default 0 check(revenue>=0),
 notes text,
 recorded_by_uid text not null references public.app_users(firebase_uid) on delete restrict,
 created_at timestamptz not null default now(),
 unique(campaign_id,metric_date)
);
create index if not exists social_campaigns_status_start_idx on public.social_campaigns(status,start_date desc);
create index if not exists social_posts_schedule_idx on public.social_posts(scheduled_at desc) where status in('idea','draft','approved','scheduled');
create index if not exists social_posts_account_idx on public.social_posts(social_account_id,scheduled_at desc);
create index if not exists social_campaign_metrics_date_idx on public.social_campaign_metrics(campaign_id,metric_date desc);

alter table public.social_campaigns enable row level security;
alter table public.social_posts enable row level security;
alter table public.social_campaign_metrics enable row level security;
revoke all on public.social_campaigns,public.social_posts,public.social_campaign_metrics from anon;
grant select,insert,update,delete on public.social_campaigns,public.social_posts,public.social_campaign_metrics to authenticated;

create policy social_campaigns_select on public.social_campaigns for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.view'));
create policy social_campaigns_insert on public.social_campaigns for insert to authenticated with check(public.is_active_codex_user() and public.has_codex_permission('social.manage') and created_by_uid=public.current_firebase_uid());
create policy social_campaigns_update on public.social_campaigns for update to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('social.manage'));
create policy social_campaigns_delete on public.social_campaigns for delete to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage'));

create policy social_posts_select on public.social_posts for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.view'));
create policy social_posts_insert on public.social_posts for insert to authenticated with check(public.is_active_codex_user() and public.has_codex_permission('social.manage') and created_by_uid=public.current_firebase_uid());
create policy social_posts_update on public.social_posts for update to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('social.manage'));
create policy social_posts_delete on public.social_posts for delete to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage'));

create policy social_campaign_metrics_select on public.social_campaign_metrics for select to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.view'));
create policy social_campaign_metrics_insert on public.social_campaign_metrics for insert to authenticated with check(public.is_active_codex_user() and public.has_codex_permission('social.manage') and recorded_by_uid=public.current_firebase_uid());
create policy social_campaign_metrics_update on public.social_campaign_metrics for update to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage')) with check(public.is_active_codex_user() and public.has_codex_permission('social.manage'));
create policy social_campaign_metrics_delete on public.social_campaign_metrics for delete to authenticated using(public.is_active_codex_user() and public.has_codex_permission('social.manage'));

create trigger codex_audit_social_campaigns after insert or update or delete on public.social_campaigns for each row execute function public.capture_codex_audit_log();
create trigger codex_audit_social_posts after insert or update or delete on public.social_posts for each row execute function public.capture_codex_audit_log();
create trigger codex_audit_social_campaign_metrics after insert or update or delete on public.social_campaign_metrics for each row execute function public.capture_codex_audit_log();
