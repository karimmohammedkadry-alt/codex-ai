-- Preserve whether a stored metric is a true daily period or a point-in-time
-- cumulative counter. TikTok Display API returns lifetime video counters.
alter table public.social_account_insights_daily
  add column if not exists metrics_basis text not null default 'daily_period'
  check (metrics_basis in ('daily_period','lifetime_snapshot'));

alter table public.social_post_metrics_daily
  add column if not exists metrics_basis text not null default 'lifetime_snapshot'
  check (metrics_basis in ('daily_period','lifetime_snapshot'));

comment on column public.social_account_insights_daily.metrics_basis is
  'daily_period = provider daily metric; lifetime_snapshot = cumulative counter observed at captured_at.';
comment on column public.social_post_metrics_daily.metrics_basis is
  'lifetime_snapshot = cumulative post counter observed at captured_at; never interpret as daily increment.';
