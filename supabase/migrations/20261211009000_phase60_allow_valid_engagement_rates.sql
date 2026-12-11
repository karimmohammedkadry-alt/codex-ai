-- Engagements can exceed unique reach when one person interacts multiple times.
alter table public.social_post_metrics_daily
  drop constraint if exists social_post_metrics_daily_engagement_rate_check;

alter table public.social_post_metrics_daily
  add constraint social_post_metrics_daily_engagement_rate_check
  check (engagement_rate is null or engagement_rate >= 0);
