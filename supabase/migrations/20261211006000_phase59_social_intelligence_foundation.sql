-- Phase 59: secure multi-provider social intelligence foundation.
-- Facebook, Instagram and TikTok are supported from the same initial schema.
-- OAuth credentials are NEVER stored in client-readable tables. Store provider
-- tokens in Supabase Vault/Edge Function secrets and keep only a server-side
-- reference only in server-side Vault/Edge Function configuration. Provider sync workers use the service role.

alter table public.social_accounts
  add column if not exists provider_account_id text,
  add column if not exists last_synced_at timestamptz,
  add column if not exists last_sync_error text;

alter table public.social_posts
  add column if not exists provider_post_id text,
  add column if not exists provider_permalink text;

create unique index if not exists social_posts_provider_identity_idx
  on public.social_posts(social_account_id, provider_post_id)
  where provider_post_id is not null;

create table if not exists public.social_provider_connections (
  id uuid primary key default gen_random_uuid(),
  social_account_id uuid not null unique references public.social_accounts(id) on delete cascade,
  provider text not null check (provider in ('facebook','instagram','tiktok')),
  provider_account_id text,
  connection_status text not null default 'authorization_required'
    check (connection_status in ('authorization_required','connected','needs_attention','disconnected')),
  granted_scopes text[] not null default '{}',
  token_expires_at timestamptz,
  connected_at timestamptz,
  last_synced_at timestamptz,
  last_sync_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists social_provider_connections_provider_status_idx
  on public.social_provider_connections(provider, connection_status);

create table if not exists public.social_account_insights_daily (
  id uuid primary key default gen_random_uuid(),
  social_account_id uuid not null references public.social_accounts(id) on delete cascade,
  metric_date date not null,
  followers bigint check (followers is null or followers >= 0),
  reach bigint check (reach is null or reach >= 0),
  impressions bigint check (impressions is null or impressions >= 0),
  profile_visits bigint check (profile_visits is null or profile_visits >= 0),
  views bigint check (views is null or views >= 0),
  interactions bigint check (interactions is null or interactions >= 0),
  follows bigint check (follows is null or follows >= 0),
  unfollows bigint check (unfollows is null or unfollows >= 0),
  source text not null check (source in ('platform_api','manual')),
  captured_at timestamptz not null default now(),
  provider_payload_version text,
  created_at timestamptz not null default now(),
  unique (social_account_id, metric_date)
);
create index if not exists social_account_insights_daily_date_idx
  on public.social_account_insights_daily(social_account_id, metric_date desc);

create unique index if not exists social_posts_id_account_identity_idx
  on public.social_posts(id, social_account_id);

create table if not exists public.social_post_metrics_daily (
  id uuid primary key default gen_random_uuid(),
  social_post_id uuid not null references public.social_posts(id) on delete cascade,
  social_account_id uuid not null references public.social_accounts(id) on delete cascade,
  metric_date date not null,
  views bigint check (views is null or views >= 0),
  reach bigint check (reach is null or reach >= 0),
  impressions bigint check (impressions is null or impressions >= 0),
  likes bigint check (likes is null or likes >= 0),
  comments bigint check (comments is null or comments >= 0),
  shares bigint check (shares is null or shares >= 0),
  saves bigint check (saves is null or saves >= 0),
  interactions bigint check (interactions is null or interactions >= 0),
  engagement_rate numeric(9,4) check (engagement_rate is null or (engagement_rate >= 0 and engagement_rate <= 100)),
  source text not null check (source in ('platform_api','manual')),
  captured_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (social_post_id, metric_date),
  constraint social_post_metrics_post_account_consistency_fk
    foreign key (social_post_id, social_account_id)
    references public.social_posts(id, social_account_id) on delete cascade
);
create index if not exists social_post_metrics_daily_date_idx
  on public.social_post_metrics_daily(social_account_id, metric_date desc);
create index if not exists social_post_metrics_daily_post_idx
  on public.social_post_metrics_daily(social_post_id, metric_date desc);

create table if not exists public.social_sync_runs (
  id uuid primary key default gen_random_uuid(),
  social_account_id uuid not null references public.social_accounts(id) on delete cascade,
  provider text not null check (provider in ('facebook','instagram','tiktok')),
  status text not null check (status in ('queued','running','succeeded','partial','failed')),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  accounts_updated integer not null default 0 check (accounts_updated >= 0),
  posts_updated integer not null default 0 check (posts_updated >= 0),
  metrics_updated integer not null default 0 check (metrics_updated >= 0),
  sanitized_error text,
  created_at timestamptz not null default now()
);
create index if not exists social_sync_runs_account_started_idx
  on public.social_sync_runs(social_account_id, started_at desc);

alter table public.social_provider_connections enable row level security;
alter table public.social_account_insights_daily enable row level security;
alter table public.social_post_metrics_daily enable row level security;
alter table public.social_sync_runs enable row level security;

revoke all on public.social_provider_connections,
  public.social_account_insights_daily,
  public.social_post_metrics_daily,
  public.social_sync_runs from anon, authenticated;
grant select on public.social_provider_connections,
  public.social_account_insights_daily,
  public.social_post_metrics_daily,
  public.social_sync_runs to authenticated;

create policy social_provider_connections_select
  on public.social_provider_connections for select to authenticated
  using (public.is_active_codex_user()
    and public.has_codex_permission('social.view')
    and exists (select 1 from public.social_accounts a where a.id = social_account_id));

create policy social_account_insights_daily_select
  on public.social_account_insights_daily for select to authenticated
  using (public.is_active_codex_user()
    and public.has_codex_permission('social.view')
    and exists (select 1 from public.social_accounts a where a.id = social_account_id));

create policy social_post_metrics_daily_select
  on public.social_post_metrics_daily for select to authenticated
  using (public.is_active_codex_user()
    and public.has_codex_permission('social.view')
    and exists (select 1 from public.social_accounts a where a.id = social_account_id));

create policy social_sync_runs_select
  on public.social_sync_runs for select to authenticated
  using (public.is_active_codex_user()
    and public.has_codex_permission('social.view')
    and exists (select 1 from public.social_accounts a where a.id = social_account_id));

-- The provider sync worker is the only writer for OAuth metadata, daily
-- snapshots and sync history. It uses the Supabase service role and must
-- sanitize provider errors before persisting them.
